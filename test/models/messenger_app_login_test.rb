require "test_helper"

class MessengerAppLoginTest < ActiveSupport::TestCase
  setup do
    @messenger = messengers(:messenger_two)
  end

  test "setting an app password creates a messenger login with the messenger's email" do
    assert @messenger.update(app_password: "secret-pass-1")

    login = @messenger.reload.user
    assert login.role_messenger?
    assert_equal @messenger.email, login.email
    assert login.valid_password?("secret-pass-1")
  end

  test "a new app password signs the messenger's phones out" do
    @messenger.update!(app_password: "secret-pass-1")
    token, _raw = ApiToken.issue!(user: @messenger.user)

    @messenger.update!(app_password: "secret-pass-2")
    assert token.reload.revoked_at.present?
  end

  test "an email that belongs to a staff login can't become an app login" do
    @messenger.email = users(:admin).email
    @messenger.app_password = "secret-pass-1"

    refute @messenger.save
    assert_includes @messenger.errors[:email].join, "admin"
    assert users(:admin).reload.role_admin?
  end

  test "an app login needs an email and a long enough password" do
    @messenger.email = nil
    @messenger.app_password = "secret-pass-1"
    refute @messenger.valid?
    assert @messenger.errors[:email].any?

    @messenger.email = "sarah.app@fastdelivery.com"
    @messenger.app_password = "short"
    refute @messenger.valid?
    assert @messenger.errors[:app_password].any?
  end

  test "a login without the messenger role can't be linked" do
    @messenger.user = users(:sender)
    refute @messenger.valid?
    assert @messenger.errors[:user].any?
  end

  test "update_location! stores latitude, longitude and the time" do
    @messenger.update_location!(latitude: "31.7683", longitude: "35.2137", accuracy: 8)

    assert_in_delta 31.7683, @messenger.reload.latitude
    assert_in_delta 35.2137, @messenger.longitude
    assert @messenger.location_updated_at > 1.minute.ago
  end

  test "update_location! refuses impossible coordinates" do
    assert_raises(ArgumentError) { @messenger.update_location!(latitude: 91, longitude: 0) }
    assert_raises(ArgumentError) { @messenger.update_location!(latitude: "abc", longitude: 0) }
  end

  test "locations saved in the old lat/lng format still read" do
    @messenger.update_columns(current_location: { "lat" => 1.5, "lng" => 2.5 })
    assert_equal 1.5, @messenger.reload.latitude
    assert_equal 2.5, @messenger.longitude
  end
end
