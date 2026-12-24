# frozen_string_literal: true

require "test_helper"

class RescueExportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @old = create_upload("https://cloud-abc-hack-club-bot.vercel.app/0a.png")
    @newer = create_upload("https://cloud-abc-hack-club-bot.vercel.app/1b.png")
    create_upload("https://example.com/c.png")
    create_upload(nil)
  end

  test "is a 404 without the right token" do
    get "/rescue/export"
    assert_response :not_found
    get "/rescue/export", headers: { "X-Export-Token" => "wrong" }
    assert_response :not_found
    assert_empty response.body
  end

  test "lists only old cdn uploads and pages through them" do
    stub_const(RescueExportsController, :TOKEN_SHA256, Digest::SHA256.hexdigest("test")) do
      stub_const(RescueExportsController, :PAGE_SIZE, 1) do
        first, second = [ @old, @newer ].sort_by(&:id)
        get "/rescue/export", headers: { "X-Export-Token" => "test" }
        assert_equal [ [ first.id, first.original_url, first.cdn_url ] ], response.parsed_body
        assert_equal "no-store", response.headers["Cache-Control"]
        get "/rescue/export", params: { after: first.id }, headers: { "X-Export-Token" => "test" }
        assert_equal [ [ second.id, second.original_url, second.cdn_url ] ], response.parsed_body
        get "/rescue/export", params: { after: second.id }, headers: { "X-Export-Token" => "test" }
        assert_equal [], response.parsed_body
      end
    end
  end

  private

  def create_upload(original_url)
    id = SecureRandom.uuid_v7
    blob = ActiveStorage::Blob.create_and_upload!(io: file_fixture("test.png").open, filename: "a.png", content_type: "image/png", key: "#{id}/a.png")
    users(:one).uploads.create!(id: id, blob: blob, provenance: :web, original_url: original_url)
  end
end
