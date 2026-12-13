# Bearer tokens for the messenger phone app. Only a SHA-256 digest is stored,
# so a database leak does not expose working tokens.
class ApiToken < ApplicationRecord
  TOUCH_INTERVAL = 5.minutes

  belongs_to :user

  validates :token_digest, presence: true, uniqueness: true

  scope :active, -> { where(revoked_at: nil) }

  # Returns [api_token, raw_token]. The raw token is shown once and never stored.
  def self.issue!(user:, name: nil)
    raw = SecureRandom.urlsafe_base64(32)
    token = create!(user: user, name: name.to_s.truncate(100).presence, token_digest: digest(raw))
    [ token, raw ]
  end

  def self.authenticate(raw)
    return nil if raw.blank?

    token = active.includes(:user).find_by(token_digest: digest(raw))
    token&.touch_last_used!
    token
  end

  def self.digest(raw)
    OpenSSL::Digest::SHA256.hexdigest(raw.to_s)
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def touch_last_used!(now = Time.current)
    return if last_used_at.present? && last_used_at > now - TOUCH_INTERVAL

    update_column(:last_used_at, now)
  end
end
