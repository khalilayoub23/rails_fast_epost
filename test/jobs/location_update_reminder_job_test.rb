require "test_helper"

class LocationUpdateReminderJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @task = tasks(:task_one)
    @messenger = messengers(:messenger_two)
    @task.update_columns(status: Task.statuses[:in_transit], messenger_id: @messenger.id)
    ActionMailer::Base.deliveries.clear
  end

  test "reminds a messenger carrying a parcel whose location is out of date" do
    @messenger.update_columns(current_location: { "lat" => 32.08, "lng" => 34.78, "updated_at" => 2.hours.ago.iso8601 })

    assert_equal 1, LocationUpdateReminderJob.perform_now
    assert_includes ActionMailer::Base.deliveries.flat_map(&:to), @messenger.email
  end

  test "reminds a messenger who never shared a location" do
    @messenger.update_columns(current_location: {})

    assert_equal 1, LocationUpdateReminderJob.perform_now
  end

  test "does not remind a messenger whose location is recent" do
    @messenger.update_columns(current_location: { "lat" => 32.08, "lng" => 34.78, "updated_at" => 5.minutes.ago.iso8601 })

    assert_equal 0, LocationUpdateReminderJob.perform_now
    assert_empty ActionMailer::Base.deliveries
  end

  test "does not remind an offline messenger" do
    @messenger.update_columns(status: Messenger.statuses[:offline], current_location: {})

    assert_equal 0, LocationUpdateReminderJob.perform_now
  end
end
