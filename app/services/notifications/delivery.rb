module Notifications
  class Delivery
    class << self
      def email(mailer, message_type:, notifiable:)
        deliver(mailer, channel: :email, message_type: message_type, notifiable: notifiable) do
          if Rails.env.test?
            mailer.deliver_now
          else
            mailer.deliver_later
          end
        end
      end

      def sms(recipient:, message_type:, body:)
        response = SmsDelivery.deliver!(
          to: phone_number_for(recipient),
          body: body,
          metadata: { recipient_id: recipient.try(:id), message_type: message_type }
        )

        status_value = response.status.to_s == NotificationLog::STATUSES[:skipped] ? NotificationLog::STATUSES[:skipped] : NotificationLog::STATUSES[:sent]

        NotificationLog.record!(
          message_type: message_type,
          channel: :sms,
          status: status_value,
          notifiable: recipient,
          provider_message_id: response.sid,
          metadata: { body_preview: body.to_s.truncate(140) }
        )
      rescue StandardError => e
        NotificationLog.record!(
          message_type: message_type,
          channel: :sms,
          status: NotificationLog::STATUSES[:failed],
          notifiable: recipient,
          metadata: { error: e.message }
        )
      end

      # Sends to every phone the recipient has registered. Tokens FCM no longer knows are removed.
      def push(recipient:, message_type:, data:, notification: nil, ttl: 3600)
        recipient.devices.find_each do |device|
          push_to_device(device, recipient: recipient, message_type: message_type, data: data, notification: notification, ttl: ttl)
        end
      end

      private

      def push_to_device(device, recipient:, message_type:, data:, notification:, ttl:)
        response = PushDelivery.deliver!(token: device.token, data: data, notification: notification, ttl: ttl)

        if response.status == :unregistered
          device.destroy
          status_value = NotificationLog::STATUSES[:failed]
          metadata = { device_id: device.id, error: "device token no longer registered; removed" }
        else
          status_value = response.status == :skipped ? NotificationLog::STATUSES[:skipped] : NotificationLog::STATUSES[:sent]
          metadata = { device_id: device.id, data_type: data[:type] || data["type"] }
        end

        NotificationLog.record!(
          message_type: message_type,
          channel: :push,
          status: status_value,
          notifiable: recipient,
          provider_message_id: response.message_id,
          metadata: metadata
        )
      rescue StandardError => e
        NotificationLog.record!(
          message_type: message_type,
          channel: :push,
          status: NotificationLog::STATUSES[:failed],
          notifiable: recipient,
          metadata: { device_id: device.id, error: e.message }
        )
        Rails.logger.error "[NotificationService] PUSH delivery failed: #{e.message}"
      end

      def deliver(mailer, channel:, message_type:, notifiable:)
        yield

        NotificationLog.record!(
          message_type: message_type,
          channel: channel,
          status: NotificationLog::STATUSES[:sent],
          notifiable: notifiable
        )
      rescue StandardError => e
        NotificationLog.record!(
          message_type: message_type,
          channel: channel,
          status: NotificationLog::STATUSES[:failed],
          notifiable: notifiable,
          metadata: { error: e.message }
        )
        Rails.logger.error "[NotificationService] #{channel.upcase} delivery failed: #{e.message}"
      end

      def phone_number_for(record)
        return nil if record.blank?

        if record.respond_to?(:phone)
          record.phone
        elsif record.respond_to?(:phones)
          Array(record.phones).first
        end
      end
    end
  end
end
