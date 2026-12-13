# Reminds messengers who are carrying parcels to share their location.
#
# LocationUpdateRequested existed but nothing ever sent it. Customers track in-transit parcels
# by the messenger's last location, so this job reminds each messenger with an in-transit task
# whose location is missing or older than STALE_AFTER. Email/SMS preferences and quiet hours
# are respected by the notification layer.
class LocationUpdateReminderJob < ApplicationJob
  queue_as :default

  STALE_AFTER = 30.minutes

  def perform
    cutoff = STALE_AFTER.ago
    messenger_ids = Task.in_transit.where.not(messenger_id: nil).distinct.pluck(:messenger_id)
    reminded = 0

    Messenger.where(id: messenger_ids).where.not(status: :offline).find_each do |messenger|
      next unless messenger.location_stale?(cutoff)

      NotificationService.notify_location_update_requested(messenger)
      reminded += 1
    end

    reminded
  end
end
