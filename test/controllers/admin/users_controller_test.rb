require "test_helper"

class Admin::UsersControllerTest < ActionDispatch::IntegrationTest
  test "admin can view a user" do
    admin = users(:one)
    admin.update!(is_admin: true)
    sign_in admin

    get admin_user_url(users(:two))

    assert_response :success
    assert_select "form[action=?]", admin_user_path(users(:two))
    assert_select "input[name=authenticity_token]"
  end

  test "non-admins are redirected" do
    sign_in users(:one)

    get admin_user_url(users(:two))

    assert_redirected_to root_url
  end
end
