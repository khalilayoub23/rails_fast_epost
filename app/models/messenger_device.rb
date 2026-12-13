# A phone running the messenger app, identified by its Firebase Cloud Messaging token.
class MessengerDevice < ApplicationRecord
  PLATFORMS = %w[android].freeze

  belongs_to :messenger

  validates :token, presence: true, uniqueness: true, length: { maximum: 4096 }
  validates :platform, inclusion: { in: PLATFORMS }

  # A token belongs to one phone. If another messenger signs in on the same phone,
  # the token moves to them so pushes never reach the previous messenger's account.
  def self.register!(messenger:, token:, platform: "android", app_version: nil)
    device = find_or_initialize_by(token: token)
    device.assign_attributes(
      messenger: messenger,
      platform: platform.presence || "android",
      app_version: app_version.to_s.truncate(50).presence,
      last_seen_at: Time.current
    )
    device.save!
    device
  end
end
