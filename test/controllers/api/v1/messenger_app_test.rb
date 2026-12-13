require "test_helper"

class Api::V1::MessengerAppTest < ActionDispatch::IntegrationTest
  setup do
    @messenger = messengers(:messenger_one)
    @user = users(:messenger_app_user)
    @messenger.update_columns(user_id: @user.id)
  end

  def sign_in_app(email: @user.email, password: "password123")
    post "/api/v1/messenger/session", params: { email: email, password: password, device_name: "Pixel 8" }, as: :json
  end

  def auth_headers
    sign_in_app
    { "Authorization" => "Bearer #{response.parsed_body['token']}" }
  end

  test "a messenger signs in with email and password and gets a token" do
    sign_in_app
    assert_response :created
    assert response.parsed_body["token"].present?
    assert_equal @messenger.id, response.parsed_body.dig("messenger", "id")
    refute ApiToken.exists?(token_digest: response.parsed_body["token"]), "the raw token must not be stored"
  end

  test "a wrong password is refused" do
    sign_in_app(password: "wrong-password")
    assert_response :unauthorized
  end

  test "a login without the messenger role can't sign in to the app" do
    sign_in_app(email: users(:admin).email, password: "password")
    assert_response :unauthorized
  end

  test "requests without a valid token are refused" do
    get "/api/v1/messenger/me", as: :json
    assert_response :unauthorized

    get "/api/v1/messenger/me", headers: { "Authorization" => "Bearer not-a-real-token" }, as: :json
    assert_response :unauthorized
  end

  test "the app uploads a location" do
    headers = auth_headers
    post "/api/v1/messenger/location",
      params: { latitude: 32.0853, longitude: 34.7818, accuracy: 12.5 }, headers: headers, as: :json

    assert_response :created
    @messenger.reload
    assert_in_delta 32.0853, @messenger.latitude
    assert_in_delta 34.7818, @messenger.longitude
    assert_equal 12.5, @messenger.current_location["accuracy"]
    refute @messenger.location_stale?(1.minute.ago)
  end

  test "an impossible location is refused" do
    post "/api/v1/messenger/location", params: { latitude: 120, longitude: 34 }, headers: auth_headers, as: :json
    assert_response :unprocessable_entity
  end

  test "going on and off duty sets the messenger status" do
    headers = auth_headers
    @messenger.tasks.update_all(status: Task.statuses[:delivered])

    patch "/api/v1/messenger/status", params: { on_duty: true }, headers: headers, as: :json
    assert_response :success
    assert @messenger.reload.available?

    patch "/api/v1/messenger/status", params: { on_duty: false }, headers: headers, as: :json
    assert @messenger.reload.offline?
  end

  test "a phone registers for push, and a token moves when someone else signs in on that phone" do
    headers = auth_headers
    post "/api/v1/messenger/devices", params: { token: "fcm-token-1", app_version: "1.0" }, headers: headers, as: :json
    assert_response :created
    assert_equal [ "fcm-token-1" ], @messenger.devices.pluck(:token)

    other = messengers(:messenger_two)
    MessengerDevice.register!(messenger: other, token: "fcm-token-1")
    assert_empty @messenger.devices.reload
    assert_equal 1, other.devices.count
  end

  test "signing out revokes the token and removes the phone's push token" do
    headers = auth_headers
    post "/api/v1/messenger/devices", params: { token: "fcm-token-2" }, headers: headers, as: :json

    delete "/api/v1/messenger/session", params: { device_token: "fcm-token-2" }, headers: headers, as: :json
    assert_response :no_content
    assert_empty @messenger.devices.reload

    get "/api/v1/messenger/me", headers: headers, as: :json
    assert_response :unauthorized
  end

  test "tasks lists the messenger's open tasks and the waiting ones without customer details" do
    waiting = tasks(:one).dup
    waiting.assign_attributes(barcode: "WAIT-#{SecureRandom.hex(3)}", messenger: nil, status: :pending, published: true)
    waiting.save!(validate: false)

    get "/api/v1/messenger/tasks", headers: auth_headers, as: :json
    assert_response :success

    waiting_json = response.parsed_body["waiting"].find { |task| task["id"] == waiting.id }
    assert waiting_json, "the unassigned published task is listed as waiting"
    refute waiting_json.key?("customer_name")
    response.parsed_body["assigned"].each { |task| assert_includes %w[pending in_transit], task["status"] }
  end
end
