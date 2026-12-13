require "test_helper"

class SignUpRoleTest < ActionDispatch::IntegrationTest
  def sign_up(role:)
    post user_registration_path, params: {
      user: {
        email: "new-#{SecureRandom.hex(4)}@example.com",
        password: "password123",
        password_confirmation: "password123",
        role: role,
        user_type: "sender"
      }
    }
    User.order(:created_at).last
  end

  test "signing up can't grant a staff role" do
    %w[admin manager operations_manager carrier messenger].each do |role|
      user = sign_up(role: role)
      assert_equal "sender", user.role, "sign-up with role #{role} must not grant it"
    end
  end

  test "signing up can pick a role people choose for themselves" do
    assert_equal "lawyer", sign_up(role: "lawyer").role
  end

  test "editing the profile can't grant a staff role" do
    user = users(:viewer)
    sign_in user
    put user_registration_path, params: { user: { role: "admin", current_password: "password" } }
    assert_equal "sender", user.reload.role
  end
end
