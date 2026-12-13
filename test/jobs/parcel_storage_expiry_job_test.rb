require "test_helper"

class ParcelStorageExpiryJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @task = tasks(:failed_task)
    ActionMailer::Base.deliveries.clear
  end

  test "returns a parcel to the sender once its storage window has passed" do
    @task.update_columns(stored_until: 1.hour.ago)

    assert_equal 1, ParcelStorageExpiryJob.perform_now

    @task.reload
    assert @task.returned?
    assert_not @task.awaiting_customer_response?
    assert_nil @task.stored_until

    event = @task.tracking_events.find_by!(event_type: "storage_expired")
    assert_equal "Storage Period Expired", event.title
    assert_equal "returned", event.status
  end

  test "emails the customer that the parcel is being returned" do
    @task.update_columns(stored_until: 1.hour.ago)

    ParcelStorageExpiryJob.perform_now

    recipients = ActionMailer::Base.deliveries.flat_map(&:to)
    assert_includes recipients, @task.customer.email
  end

  test "leaves a parcel alone while its storage window is still open" do
    @task.update_columns(stored_until: 1.hour.from_now)

    assert_equal 0, ParcelStorageExpiryJob.perform_now

    @task.reload
    assert @task.failed?
    assert @task.awaiting_customer_response?
    assert_empty ActionMailer::Base.deliveries
  end

  test "leaves a parcel alone once the customer has responded" do
    @task.update_columns(stored_until: 1.hour.ago, awaiting_customer_response: false)

    assert_equal 0, ParcelStorageExpiryJob.perform_now
    assert @task.reload.failed?
  end

  test "expire_storage! is a no-op when called twice" do
    @task.update_columns(stored_until: 1.hour.ago)

    assert @task.expire_storage!
    assert_not @task.reload.expire_storage!
    assert_equal 1, @task.tracking_events.where(event_type: "storage_expired").count
  end
end
