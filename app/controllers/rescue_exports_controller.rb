# frozen_string_literal: true

# temporary, for moving scrapbook off the vercel-era cdn, delete once that is done
class RescueExportsController < ApplicationController
  TOKEN_SHA256 = "e815d639b0cee6ca5a013a6e47b8cd7a28ca136a721e0f0a6f43024e61403cbe"
  PAGE_SIZE = 1000

  skip_before_action :require_authentication!
  before_action :require_token

  def show
    uploads = Upload.includes(:blob).where("original_url LIKE 'https://cloud-%'").order(:id).limit(PAGE_SIZE)
    uploads = uploads.where("uploads.id > ?", params[:after]) if params[:after].present?

    response.set_header("Cache-Control", "no-store")
    render json: uploads.map { |upload| [ upload.id, upload.original_url, upload.cdn_url ] }
  end

  private

  def require_token
    digest = Digest::SHA256.hexdigest(request.headers["X-Export-Token"].to_s)
    head :not_found unless ActiveSupport::SecurityUtils.secure_compare(digest, TOKEN_SHA256)
  end
end
