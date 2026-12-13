module Notifications
  module Events
    class LocationUpdateRequested < BaseEvent
      def initialize(messenger:)
        @messenger = messenger
        super(task: nil, actor: messenger, message_type: message_type_for(:location_update_requested))
      end

      def deliver
        return if @messenger.blank?

        # With the phone app installed, the request is a silent push: the app reads the
        # position and uploads it in the background, so the messenger does nothing.
        if push_allowed?(@messenger)
          deliver_push(
            recipient: @messenger,
            message_type: message_type,
            data: { type: "location_request" },
            ttl: 10.minutes
          )
          log_notification(:location_update_requested, @messenger, channel: :push)
          return
        end

        if email_allowed?(@messenger)
          deliver_email(TaskMailer.location_update_reminder(@messenger), message_type: message_type, notifiable: @messenger)
        end

        if sms_allowed?(@messenger)
          deliver_sms(
            recipient: @messenger,
            message_type: message_type,
            body: builder.sms(:location_update_requested, messenger: @messenger)
          )
        end

        log_notification(:location_update_requested, @messenger)
      end

      private

      def builder
        # No task context, but builder still needed for SMS copy.
        @builder ||= Notifications::MessageBuilder.new(nil)
      end
    end
  end
end
