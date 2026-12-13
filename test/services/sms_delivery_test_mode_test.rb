require "test_helper"

# The scheduled jobs notify real customers and messengers in production. This guards that the
# test suite (and CI, which sets no Twilio credentials) can never send a live SMS.
class SmsDeliveryTestModeTest < ActiveSupport::TestCase
  test "SMS is skipped without Twilio credentials and no Twilio client is built" do
    skip "Twilio credentials are set in this environment" if SmsDelivery.enabled?

    Twilio::REST::Client.stub(:new, ->(*) { flunk "a live Twilio client was built" }) do
      response = SmsDelivery.deliver!(to: "+972500000000", body: "test")
      assert_equal :skipped, response.status
    end
  end

  test "test mail never leaves the process" do
    assert_equal :test, ActionMailer::Base.delivery_method
  end
end
