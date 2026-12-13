class Messenger < ApplicationRecord
  include Notifiable

  # Associations
  belongs_to :carrier, optional: true
  # The login the messenger uses in the phone app.
  belongs_to :user, optional: true, inverse_of: :messenger_profile
  has_many :tasks, dependent: :restrict_with_error
  has_many :devices, class_name: "MessengerDevice", dependent: :destroy

  # Enums
  enum :status, { available: 0, busy: 1, offline: 2 }
  enum :vehicle_type, { van: 0, motorcycle: 1, bicycle: 2, car: 3, truck: 4 }

  # Validations
  validates :name, presence: true
  validates :phone, presence: true
  validates :status, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :employee_id, uniqueness: true, allow_blank: true
  validates :user_id, uniqueness: true, allow_nil: true
  validate :user_must_have_messenger_role
  validates :on_time_rate, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }, allow_nil: true

  # Scopes
  scope :available, -> { where(status: :available) }
  scope :busy, -> { where(status: :busy) }
  scope :offline, -> { where(status: :offline) }
  scope :for_carrier, ->(carrier_id) { where(carrier_id: carrier_id) }
  scope :top_performers, -> { where("on_time_rate >= ?", 95).order(on_time_rate: :desc) }
  scope :with_vehicle, -> { where.not(vehicle_type: nil) }

  # Set by admins to create or reset the messenger's phone app login (their email + this password).
  attr_accessor :app_password

  validate :app_login_can_be_set, if: -> { app_password.present? }

  # Callbacks
  after_initialize :set_defaults, if: :new_record?
  after_save :sync_app_login

  # Methods
  def display_name
    carrier.present? ? "#{name} (#{carrier.name})" : name
  end

  def active_tasks
    tasks.where(status: [ :pending, :in_transit ])
  end

  def active_tasks_count
    active_tasks.count
  end

  # Stores a position reported by the phone app or entered by an admin.
  # Keys are strings because current_location is jsonb.
  def update_location!(latitude:, longitude:, accuracy: nil, recorded_at: nil)
    latitude = Float(latitude)
    longitude = Float(longitude)
    unless latitude.between?(-90, 90) && longitude.between?(-180, 180)
      raise ArgumentError, "latitude must be between -90 and 90 and longitude between -180 and 180"
    end

    reported_at = recorded_at.present? ? Time.zone.parse(recorded_at.to_s) : nil
    reported_at = Time.current if reported_at.nil? || reported_at > 5.minutes.from_now

    location = {
      "latitude" => latitude,
      "longitude" => longitude,
      "updated_at" => reported_at.iso8601
    }
    location["accuracy"] = Float(accuracy).round(1) if accuracy.present?

    update!(current_location: location)
  end

  def latitude
    location_value("latitude", "lat")
  end

  def longitude
    location_value("longitude", "lng")
  end

  def location_updated_at
    value = current_location.is_a?(Hash) ? current_location["updated_at"] : nil
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end

  # On duty in the app: busy while tasks are open, otherwise available.
  def go_on_duty!
    update!(status: active_tasks.exists? ? :busy : :available)
  end

  def go_off_duty!
    update!(status: :offline)
  end

  # True when the messenger has never reported a location, or last reported it before cutoff.
  def location_stale?(cutoff)
    reported_at = location_updated_at
    reported_at.nil? || reported_at < cutoff
  end

  def calculate_on_time_rate
    return 0.0 if total_deliveries.zero?

    on_time = tasks.where(status: :delivered).where("delivered_at <= expected_delivery_date").count
    ((on_time.to_f / total_deliveries) * 100).round(1)
  end

  def update_performance_metrics
    self.total_deliveries = tasks.where(status: :delivered).count
    self.on_time_rate = calculate_on_time_rate
    save
  end

  def mark_busy!
    update(status: :busy)
  end

  def mark_available!
    update(status: :available) if active_tasks_count.zero?
  end

  def mark_offline!
    update(status: :offline)
  end

  def working_today?
    return true if working_hours.blank?

    day = Date.current.strftime("%A").downcase
    working_hours[day].present?
  end

  private

  # Rows written before this change used "lat"/"lng".
  def location_value(key, legacy_key)
    return nil unless current_location.is_a?(Hash)

    current_location[key] || current_location[legacy_key]
  end

  def app_login_can_be_set
    if email.blank?
      errors.add(:email, "is needed for the app login")
      return
    end

    min_length = Devise.password_length.min
    errors.add(:app_password, "must be at least #{min_length} characters") if app_password.length < min_length

    existing = User.find_by(email: email.downcase)
    return if existing.nil? || existing == user

    if !existing.role_messenger?
      errors.add(:email, "already belongs to a #{existing.role.humanize.downcase} login, so it can't be used for the app")
    elsif existing.messenger_profile.present? && existing.messenger_profile != self
      errors.add(:email, "is already the app login of another messenger")
    end
  end

  # Creates or updates the linked login when an admin sets an app password,
  # and keeps the login's email in step with the messenger's email.
  def sync_app_login
    if app_password.present?
      login = user || User.find_by(email: email.downcase) || User.new
      login.assign_attributes(
        email: email,
        password: app_password,
        role: "messenger",
        user_type: :courier,
        full_name: name,
        phone: phone
      )
      login.save!
      update_column(:user_id, login.id) if user_id != login.id
      self.user = login
      # Changing the password signs every phone out.
      login.api_tokens.active.update_all(revoked_at: Time.current) if login.previous_changes.key?("encrypted_password") && login.previous_changes["id"].nil?
      self.app_password = nil
    elsif user.present? && saved_change_to_email? && email.present?
      user.update!(email: email)
    end
  end

  def user_must_have_messenger_role
    return if user.nil? || user.role_messenger?

    errors.add(:user, "must have the messenger role")
  end

  def set_defaults
    self.status ||= :offline
    self.total_deliveries ||= 0
    self.on_time_rate ||= 0.0
    self.current_location ||= {}
    self.working_hours ||= {}
  end
end
