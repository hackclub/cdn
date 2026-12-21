require "test_helper"

class ErrorPagesControllerTest < ActionDispatch::IntegrationTest
  test "404 page renders in the app layout" do
    get "/404"

    assert_response :not_found
    assert_select "title", "404 - Hack Club CDN"
    assert_select "h1", "Orph couldn't find that"
    assert_select "a.btn-primary[href=?]", "/"
    assert_select "meta[name=robots][content=noindex]"
  end

  test "500 page shows the sentry event id and an issue link" do
    get "/500", env: { "sentry.error_event_id" => "abc123" }

    assert_response :internal_server_error
    assert_select "h1", "Something broke on our end"
    assert_select "code", "abc123"
    assert_select "a[href=?]", "https://github.com/hackclub/cdn/issues"
  end

  test "signed in users keep the header bar" do
    sign_in users(:one)
    get "/404"

    assert_response :not_found
    assert_select "header.app-header"
  end

  test "json clients get the structured error shape" do
    get "/404", headers: { "Accept" => "application/json" }

    assert_response :not_found
    json = JSON.parse(response.body)
    assert_equal "not_found", json["code"]
    assert_equal 404, json["status"]
  end

  test "missing records render the 404 page" do
    sign_in users(:one)
    patch upload_url("00000000-0000-0000-0000-000000000000"), params: { upload: { filename: "x" } }

    assert_response :not_found
    assert_select "h1", "Orph couldn't find that"
  end
end
