require "test_helper"

class PushFcmClientTest < ActiveSupport::TestCase
  Reply = Struct.new(:code, :body) do
    def is_a?(klass)
      klass == Net::HTTPSuccess ? code.to_i.between?(200, 299) : super
    end
  end

  class RecordingClient < Push::FcmClient
    attr_reader :requests

    def initialize(replies:, **kwargs)
      super(**kwargs)
      @replies = replies
      @requests = []
    end

    private

    def perform(uri, request)
      @requests << [ uri, request ]
      @replies.shift
    end
  end

  setup do
    @key = OpenSSL::PKey::RSA.new(2048)
    @account = {
      "project_id" => "fast-epost-test",
      "client_email" => "push@fast-epost-test.iam.gserviceaccount.com",
      "private_key" => @key.to_pem,
      "token_uri" => "https://oauth2.googleapis.com/token"
    }
    Rails.cache.delete(Push::FcmClient::TOKEN_CACHE_KEY)
  end

  test "it signs a Google token request, then sends the message to the project's FCM endpoint" do
    client = RecordingClient.new(
      service_account: @account,
      replies: [
        Reply.new("200", { access_token: "ya29.test", expires_in: 3600 }.to_json),
        Reply.new("200", { name: "projects/fast-epost-test/messages/1" }.to_json)
      ]
    )

    name = client.send_message(token: "device-token", data: { type: "pending_tasks", count: 2 })
    assert_equal "projects/fast-epost-test/messages/1", name

    token_uri, token_request = client.requests.first
    assert_equal "oauth2.googleapis.com", token_uri.host
    assertion = URI.decode_www_form(token_request.body).to_h.fetch("assertion")
    signing_input, signature = assertion.rpartition(".").values_at(0, 2)
    assert @key.public_key.verify(OpenSSL::Digest.new("SHA256"), Base64.urlsafe_decode64(signature), signing_input)
    claims = JSON.parse(Base64.urlsafe_decode64(signing_input.split(".").last))
    assert_equal Push::FcmClient::SCOPE, claims["scope"]

    send_uri, send_request = client.requests.last
    assert_equal "/v1/projects/fast-epost-test/messages:send", send_uri.path
    assert_equal "Bearer ya29.test", send_request["Authorization"]
    message = JSON.parse(send_request.body).fetch("message")
    assert_equal "device-token", message["token"]
    assert_equal({ "type" => "pending_tasks", "count" => "2" }, message["data"])
    assert_equal "high", message.dig("android", "priority")
  end

  test "a token FCM doesn't know raises UnregisteredToken" do
    client = RecordingClient.new(
      service_account: @account,
      replies: [
        Reply.new("200", { access_token: "ya29.test", expires_in: 3600 }.to_json),
        Reply.new("404", { error: { message: "Requested entity was not found.", details: [ { errorCode: "UNREGISTERED" } ] } }.to_json)
      ]
    )

    assert_raises(Push::FcmClient::UnregisteredToken) do
      client.send_message(token: "gone", data: { type: "location_request" })
    end
  end
end
