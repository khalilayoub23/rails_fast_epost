require "test_helper"

class Admin::MessengersLocationTest < ActionDispatch::IntegrationTest
  setup do
    sign_in users(:admin)
    @messenger = messengers(:messenger_one)
  end

  test "an admin can set a messenger's location and the page shows it" do
    patch update_location_admin_messenger_path(@messenger), params: { latitude: "32.0853", longitude: "34.7818" }

    assert_redirected_to admin_messenger_path(@messenger)
    assert_in_delta 32.0853, @messenger.reload.latitude

    get admin_messenger_path(@messenger)
    assert_response :success
    assert_includes response.body, "32.0853"
  end

  test "impossible coordinates are refused" do
    patch update_location_admin_messenger_path(@messenger), params: { latitude: "200", longitude: "34" }
    assert_redirected_to admin_messenger_path(@messenger)
    assert_equal "Invalid location data.", flash[:alert]
  end

  test "an admin can give a messenger an app login" do
    messenger = messengers(:messenger_two)
    patch admin_messenger_path(messenger), params: { messenger: { app_password: "secret-pass-1" } }

    assert_redirected_to admin_messenger_path(messenger)
    assert messenger.reload.user.role_messenger?
  end
end
