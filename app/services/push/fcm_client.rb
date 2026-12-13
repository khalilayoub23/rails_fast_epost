require "net/http"
require "json"
require "base64"

module Push
  # Sends messages through Firebase Cloud Messaging (HTTP v1 API).
  #
  # Configuration: FIREBASE_SERVICE_ACCOUNT_JSON holds the whole service account key file
  # (JSON) for the Firebase project. Without it, nothing is sent.
  class FcmClient
    SCOPE = "https://www.googleapis.com/auth/firebase.messaging".freeze
    TOKEN_CACHE_KEY = "push/fcm_client/access_token".freeze

    class Error < StandardError; end
    # FCM no longer knows the device token (app removed or token rotated).
    class UnregisteredToken < Error; end

    def self.configured?
      service_account.present?
    end

    def self.service_account
      raw = ENV["FIREBASE_SERVICE_ACCOUNT_JSON"]
      return nil if raw.blank?

      data = JSON.parse(raw)
      data if data["client_email"].present? && data["private_key"].present? && data["project_id"].present?
    rescue JSON::ParserError
      Rails.logger.error("[Push::FcmClient] FIREBASE_SERVICE_ACCOUNT_JSON is not valid JSON")
      nil
    end

    def initialize(service_account: self.class.service_account)
      raise Error, "Firebase is not configured" if service_account.blank?

      @service_account = service_account
    end

    # Returns the FCM message name (id). data values must be strings.
    def send_message(token:, data:, notification: nil, ttl: 3600)
      message = {
        token: token,
        data: data.transform_keys(&:to_s).transform_values(&:to_s),
        android: { priority: "high", ttl: "#{ttl.to_i}s" }
      }
      message[:notification] = notification if notification.present?

      response = post_json(
        URI("https://fcm.googleapis.com/v1/projects/#{@service_account['project_id']}/messages:send"),
        { message: message },
        "Authorization" => "Bearer #{access_token}"
      )
      body = parse(response)

      return body["name"] if response.is_a?(Net::HTTPSuccess)

      raise UnregisteredToken, error_message(body) if unregistered?(response, body)

      raise Error, "FCM send failed (#{response.code}): #{error_message(body)}"
    end

    private

    def access_token
      cached = Rails.cache.read(TOKEN_CACHE_KEY)
      return cached if cached.present?

      response = post_form(
        URI(token_uri),
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: signed_assertion
      )
      body = parse(response)
      raise Error, "Google token request failed (#{response.code}): #{error_message(body)}" unless response.is_a?(Net::HTTPSuccess)

      token = body.fetch("access_token")
      expires_in = body.fetch("expires_in", 3600).to_i
      Rails.cache.write(TOKEN_CACHE_KEY, token, expires_in: [ expires_in - 120, 60 ].max)
      token
    end

    def signed_assertion
      now = Time.now.to_i
      header = { alg: "RS256", typ: "JWT" }
      claims = { iss: @service_account["client_email"], scope: SCOPE, aud: token_uri, iat: now, exp: now + 3600 }
      signing_input = [ header, claims ].map { |part| base64url(part.to_json) }.join(".")
      key = OpenSSL::PKey::RSA.new(@service_account["private_key"])
      signature = key.sign(OpenSSL::Digest.new("SHA256"), signing_input)
      "#{signing_input}.#{base64url(signature)}"
    end

    def token_uri
      @service_account["token_uri"].presence || "https://oauth2.googleapis.com/token"
    end

    def base64url(value)
      Base64.urlsafe_encode64(value, padding: false)
    end

    def unregistered?(response, body)
      return true if response.code.to_i == 404

      details = Array(body.dig("error", "details"))
      details.any? { |detail| detail["errorCode"] == "UNREGISTERED" } ||
        (response.code.to_i == 400 && body.dig("error", "message").to_s.include?("registration token"))
    end

    def error_message(body)
      body.dig("error", "message") || body["error_description"] || body["error"] || "unknown error"
    end

    def parse(response)
      JSON.parse(response.body.to_s.presence || "{}")
    rescue JSON::ParserError
      {}
    end

    def post_json(uri, payload, headers = {})
      request = Net::HTTP::Post.new(uri, { "Content-Type" => "application/json" }.merge(headers))
      request.body = payload.to_json
      perform(uri, request)
    end

    def post_form(uri, form)
      request = Net::HTTP::Post.new(uri)
      request.set_form_data(form)
      perform(uri, request)
    end

    def perform(uri, request)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) do |http|
        http.request(request)
      end
    end
  end
end
