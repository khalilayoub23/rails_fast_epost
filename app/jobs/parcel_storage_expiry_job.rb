# Returns failed parcels to the sender once their storage window has run out.
#
# After a failed delivery attempt a parcel is held for Task::STORAGE_WINDOW (stored_until) while
# the customer can ask for a retry. Before this job, nothing acted when that window ended, so
# parcels stayed "awaiting customer response" forever. Each run returns every expired parcel
# through Task#expire_storage!, which notifies the customer, messenger and sender.
class ParcelStorageExpiryJob < ApplicationJob
  queue_as :default

  def perform
    returned = 0

    Task.storage_expired.find_each(batch_size: 100) do |task|
      returned += 1 if task.expire_storage!
    rescue => e
      Rails.logger.error("[ParcelStorageExpiryJob] Task ##{task.id} failed: #{e.class}: #{e.message}")
    end

    Rails.logger.info("[ParcelStorageExpiryJob] Returned #{returned} parcel(s) after storage expiry")
    returned
  end
end
