require "test_helper"

class Admin::DatabaseControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in users(:admin)
  end

  test "exports a model's table as CSV" do
    post admin_database_export_url, params: { format: "csv", table: "customers" }

    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_includes response.body.lines.first, "id"
  end

  test "exports a model's table as JSON" do
    post admin_database_export_url, params: { format: "json", table: "customers" }

    assert_response :success
    assert_kind_of Array, JSON.parse(response.body)
  end

  test "rejects a table name that is not one of the app's tables" do
    %w[csv json].each do |format|
      post admin_database_export_url, params: { format: format, table: "Kernels" }

      assert_redirected_to admin_database_path
      assert_equal "Invalid table name", flash[:alert]
    end
  end

  test "does not load a class from the table name in a SQL export" do
    post admin_database_export_url, params: { format: "sql", table: "file_utils" }

    assert_response :success
    assert_includes response.body, "-- Error: Invalid table name"
  end
end
