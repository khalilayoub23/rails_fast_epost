require "test_helper"

class PushDeliveryTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :sent

    def initialize(unregistered: [])
      @sent = []
      @unregistered = unregistered
    end

    def send_message(token:, data:, notification: nil, ttl: 3600)
      raise Push::FcmClient::UnregisteredToken, "gone" if @unregistered.include?(token)

      @sent << { token: token, data: data, ttl: ttl }
      "projects/test/messages/#{@sent.size}"
    end
  end

  setup do
    PushDelivery.reset!
    @messenger = messengers(:messenger_one)
  end

  teardown { PushDelivery.reset! }

  test "without Firebase configuration nothing is sent" do
    previous = ENV.delete("FIREBASE_SERVICE_ACCOUNT_JSON")
    response = PushDelivery.deliver!(token: "abc", data: { type: "x" })
    assert_equal :skipped, response.status
  ensure
    ENV["FIREBASE_SERVICE_ACCOUNT_JSON"] = previous if previous
  end

  test "the location request is a silent push, with no email or SMS" do
    client = FakeClient.new
    PushDelivery.client = client
    @messenger.devices.create!(token: "phone-1")

    assert_no_emails do
      NotificationService.notify_location_update_requested(@messenger)
    end

    assert_equal [ "phone-1" ], client.sent.map { |message| message[:token] }
    assert_equal "location_request", client.sent.first[:data][:type]
    log = NotificationLog.where(notifiable: @messenger, channel: "push").last
    assert_equal "sent", log.status
  end

  test "messengers without the app still get the location reminder by email" do
    PushDelivery.client = FakeClient.new
    @messenger.devices.destroy_all

    assert_emails 1 do
      NotificationService.notify_location_update_requested(@messenger)
    end
  end

  test "the pending-task alert is a push for app users and an email for the others" do
    client = FakeClient.new
    PushDelivery.client = client
    with_app = @messenger
    without_app = messengers(:messenger_two)
    with_app.devices.create!(token: "phone-2")
    without_app.devices.destroy_all

    assert_emails 1 do
      NotificationService.notify_available_messengers_about_pending_tasks([ with_app, without_app ], [ tasks(:one) ])
    end

    assert_equal [ "phone-2" ], client.sent.map { |message| message[:token] }
    assert_equal "pending_tasks", client.sent.first[:data][:type]
    assert_equal 1, client.sent.first[:data][:count]
  end

  test "a phone FCM no longer knows is removed" do
    PushDelivery.client = FakeClient.new(unregistered: [ "old-phone" ])
    device = @messenger.devices.create!(token: "old-phone")

    NotificationService.notify_location_update_requested(@messenger)

    refute MessengerDevice.exists?(device.id)
    assert_equal "failed", NotificationLog.where(notifiable: @messenger, channel: "push").last.status
  end

  test "a messenger who turned push off gets no push" do
    client = FakeClient.new
    PushDelivery.client = client
    @messenger.devices.create!(token: "phone-3")
    NotificationPreference.create!(notifiable: @messenger, channel: :push, enabled: false)

    NotificationService.notify_location_update_requested(@messenger)
    assert_empty client.sent
  end
end
