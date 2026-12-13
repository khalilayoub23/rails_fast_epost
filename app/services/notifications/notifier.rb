module Notifications
  class Notifier
    attr_reader :task, :actor

    def initialize(task: nil, actor: nil)
      @task = task
      @actor = actor
    end

    private

    def email_allowed?(record)
      contactable?(record) && channel_enabled?(record, :email)
    end

    def sms_allowed?(record)
      sms_contactable?(record) && channel_enabled?(record, :sms)
    end

    # Push goes to phones running the messenger app; it is on unless the messenger turns it off.
    def push_allowed?(record)
      record.present? && record.respond_to?(:devices) && record.devices.exists? && channel_enabled?(record, :push)
    end

    def contactable?(record)
      record.present? && record.respond_to?(:email) && record.email.present?
    end

    def sms_contactable?(record)
      record.present? && record.respond_to?(:phone) && record.phone.present?
    end

    def channel_enabled?(record, channel)
      return false if record.blank?

      preference = NotificationPreference.lookup(record, channel)
      default_enabled = channel.in?([ :email, :push ])

      if preference.nil?
        return default_enabled
      end

      preference.enabled? && !preference.quiet_hours_active?
    end

    def deliver_email(mailer, message_type:, notifiable:)
      Notifications::Delivery.email(mailer, message_type: message_type, notifiable: notifiable)
    end

    def deliver_sms(recipient:, message_type:, body:)
      Notifications::Delivery.sms(recipient: recipient, message_type: message_type, body: body)
    end

    def deliver_push(recipient:, message_type:, data:, notification: nil, ttl: 3600)
      Notifications::Delivery.push(recipient: recipient, message_type: message_type, data: data, notification: notification, ttl: ttl)
    end
  end
end
