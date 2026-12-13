# PushDelivery wraps Firebase Cloud Messaging so notification events stay decoupled from it,
# the same way SmsDelivery wraps Twilio. Without Firebase configuration it skips every send.
class PushDelivery
  Response = Struct.new(:message_id, :status, keyword_init: true)

  class << self
    attr_writer :client

    def deliver!(token:, data:, notification: nil, ttl: 3600)
      return skip("missing token") if token.blank?
      return skip("push disabled: missing configuration") unless enabled?

      message_id = client.send_message(token: token, data: data, notification: notification, ttl: ttl)
      Response.new(message_id: message_id, status: :sent)
    rescue Push::FcmClient::UnregisteredToken
      Response.new(message_id: nil, status: :unregistered)
    end

    def enabled?
      @client.present? || Push::FcmClient.configured?
    end

    def reset!
      @client = nil
    end

    private

    def client
      @client ||= Push::FcmClient.new
    end

    def skip(reason)
      Rails.logger.info "[PushDelivery] Skipping push: #{reason}"
      Response.new(message_id: nil, status: :skipped)
    end
  end
end
