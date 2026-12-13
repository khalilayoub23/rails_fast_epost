require "test_helper"

# Rails 7.2 removed the :exponentially_longer wait algorithm. With it, a
# failing job raised "Couldn't determine a delay" instead of retrying.
class SyncJobsRetryTest < ActiveJob::TestCase
  [ PaymentsSyncJob, CarrierPayoutSyncJob ].each do |job_class|
    test "#{job_class.name} schedules a retry when perform fails" do
      job = job_class.new
      job.stub(:perform, ->(*) { raise StandardError, "boom" }) do
        assert_enqueued_with(job: job_class) do
          job.perform_now
        end
      end
    end
  end
end
