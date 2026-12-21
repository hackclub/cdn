# frozen_string_literal: true

class Upload < ApplicationRecord
  include PgSearch::Model

  # UUID v7 primary key (automatic via migration)

  belongs_to :user
  belongs_to :blob, class_name: "ActiveStorage::Blob"

  after_destroy :purge_blob
  after_destroy :purge_cdn_cache

  # Delegate file metadata to blob (no duplication!)
  delegate :filename, :byte_size, :content_type, :checksum, to: :blob

  # Search configuration
  pg_search_scope :search_by_filename,
    associated_against: {
      blob: :filename
    },
    using: {
      tsearch: { prefix: true }
    }

  pg_search_scope :search,
    against: [ :original_url ],
    associated_against: {
      blob: :filename,
      user: [ :email, :name ]
    },
    using: { tsearch: { prefix: true } }

  # Aliases for consistency
  alias_method :file_size, :byte_size
  alias_method :mime_type, :content_type

  # Ensure text content types include charset=utf-8 so browsers
  # don't fall back to ISO-8859-1 and mangle unicode
  def self.normalize_content_type(content_type)
    if content_type&.start_with?("text/") && !content_type.include?("charset")
      "#{content_type}; charset=utf-8"
    else
      content_type
    end
  end

  # Provenance enum
  enum :provenance, {
    slack: "slack",
    web: "web",
    api: "api",
    rescued: "rescued"
  }, validate: true

  validates :provenance, presence: true

  scope :recent, -> { order(created_at: :desc) }
  scope :by_user, ->(user) { where(user: user) }
  scope :today, -> { where("created_at >= ?", Time.zone.now.beginning_of_day) }
  scope :this_week, -> { where("created_at >= ?", Time.zone.now.beginning_of_week) }
  scope :this_month, -> { where("created_at >= ?", Time.zone.now.beginning_of_month) }

  def human_file_size
    ActiveSupport::NumberHelper.number_to_human_size(byte_size)
  end

  # Direct URL to public R2 bucket
  # Keys embed the raw filename (spaces, U+202F in macOS screenshot names, accents), so each segment is
  # percent-encoded. A raw UTF-8 Location header is read as Latin-1 by node/Bun fetch and 404s on the mangled path.
  def assets_url
    host = ENV.fetch("CDN_ASSETS_HOST", "cdn.hackclub-assets.com")
    path = blob.key.split("/").map { |segment| ERB::Util.url_encode(segment) }.join("/")
    "https://#{host}/#{path}"
  end

  # Get CDN URL (uses external uploads controller)
  def cdn_url
    Rails.application.routes.url_helpers.external_upload_url(
      id:,
      filename:,
      host: CDNHost.host
    )
  end

  # Rename the display filename (storage key stays the same)
  def rename!(new_filename)
    sanitized = ActiveStorage::Filename.new(new_filename).sanitized

    # Preserve the original extension if the user didn't provide one
    original_ext = File.extname(blob.filename.to_s)
    new_ext = File.extname(sanitized)
    sanitized = "#{sanitized}#{original_ext}" if new_ext.blank? && original_ext.present?

    blob.update!(filename: sanitized)
  end

  def self.slack_host?(host)
    host&.downcase&.then { _1 == "slack.com" || _1.end_with?(".slack.com") } || false
  end

  # ssrf_filter pins each hop to a vetted public ip and strips Authorization on cross-origin redirects
  FETCH_OPTIONS = { max_redirects: 5, http_options: { open_timeout: 30, read_timeout: 120 } }.freeze
  HEAD_ERRORS = [ SsrfFilter::Error, IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError ].freeze

  # Create upload from URL (for API/rescue operations)
  # Checks quota via HEAD request before downloading when possible
  def self.create_from_url(url, user:, provenance:, original_url: nil, authorization: nil, filename: nil)
    headers = {}
    headers["Authorization"] = authorization if authorization.present? && slack_host?(URI.parse(url).host)
    options = FETCH_OPTIONS.merge(headers:)

    pre_check_quota_via_head(url, options, user)

    response = SsrfFilter.get(url, options)
    raise "Failed to download: #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    filename ||= extract_filename_from_url(url)
    body = response.body
    content_type = Marcel::MimeType.for(StringIO.new(body), name: filename) ||
                   response["content-type"] ||
                   "application/octet-stream"
    content_type = normalize_content_type(content_type)

    # Pre-generate upload ID for predictable storage path
    upload_id = SecureRandom.uuid_v7
    sanitized_filename = ActiveStorage::Filename.new(filename).sanitized
    storage_key = "#{upload_id}/#{sanitized_filename}"

    user.with_lock do
      blob = ActiveStorage::Blob.create_and_upload!(
        io: StringIO.new(body),
        filename: filename,
        content_type: content_type,
        identify: false,
        key: storage_key
      )

      create!(
        id: upload_id,
        user: user,
        blob: blob,
        provenance: provenance,
        original_url: original_url
      )
    end
  end

  class << self
    private

    def pre_check_quota_via_head(url, options, user)
      head_response = begin
        SsrfFilter.head(url, options)
      rescue *HEAD_ERRORS
        return
      end
      return unless head_response.is_a?(Net::HTTPSuccess)

      content_length = head_response["content-length"]&.to_i
      return unless content_length && content_length > 0

      quota_service = QuotaService.new(user)
      policy = quota_service.current_policy

      if content_length > policy.max_file_size
        raise "File too large: #{ActiveSupport::NumberHelper.number_to_human_size(content_length)} " \
              "exceeds limit of #{ActiveSupport::NumberHelper.number_to_human_size(policy.max_file_size)}"
      end

      return if quota_service.can_upload?(content_length)

      raise "File would exceed storage quota"
    end

    def extract_filename_from_url(url)
      File.basename(URI.parse(url).path).presence || "download"
    end
  end

  private

  def purge_blob
    blob.purge
  rescue Aws::S3::Errors::NoSuchKey
    Rails.logger.info("Blob #{blob.key} already deleted from S3, skipping purge")
  end

  def purge_cdn_cache = PurgeCloudflareCacheJob.perform_later(assets_url)
end
