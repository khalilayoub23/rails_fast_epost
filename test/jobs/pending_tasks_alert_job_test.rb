require "test_helper"

class PendingTasksAlertJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @task = tasks(:task_one)
    ActionMailer::Base.deliveries.clear
  end

  test "emails available messengers about tasks that have stayed unassigned" do
    @task.update_columns(status: Task.statuses[:pending], messenger_id: nil, published: true, created_at: 1.hour.ago)

    assert_equal 1, PendingTasksAlertJob.perform_now

    recipients = ActionMailer::Base.deliveries.flat_map(&:to)
    Messenger.available.where.not(email: [ nil, "" ]).each do |messenger|
      assert_includes recipients, messenger.email
    end
    assert_not_includes recipients, messengers(:messenger_four).email # offline
  end

  test "waits before alerting about a task created just now" do
    @task.update_columns(status: Task.statuses[:pending], messenger_id: nil, published: true, created_at: 1.minute.ago)

    assert_equal 0, PendingTasksAlertJob.perform_now
    assert_empty ActionMailer::Base.deliveries
  end

  test "skips tasks that already have a messenger" do
    @task.update_columns(status: Task.statuses[:pending], messenger_id: messengers(:messenger_one).id, published: true, created_at: 1.hour.ago)

    assert_equal 0, PendingTasksAlertJob.perform_now
    assert_empty ActionMailer::Base.deliveries
  end
end
