module Admin
  class DatabaseController < ApplicationController
    before_action :require_admin!

    # GET /admin/database
    def index
      @stats = {
        size: database_size,
        tables: table_statistics,
        recent_backups: list_backups
      }
    end

    # POST /admin/database/export
    def export
      format = params[:format] || "sql"
      table = params[:table]

      case format
      when "sql"
        export_sql(table)
      when "csv"
        export_csv(table)
      when "json"
        export_json(table)
      else
        redirect_to admin_database_path, alert: "Invalid export format"
      end
    end

    # POST /admin/database/import
    def import
      uploaded_file = params[:file]

      unless uploaded_file
        redirect_to admin_database_path, alert: "No file uploaded"
        return
      end

      format = File.extname(uploaded_file.original_filename).delete(".")

      case format
      when "sql"
        import_sql(uploaded_file)
      when "csv"
        import_csv(uploaded_file)
      else
        redirect_to admin_database_path, alert: "Unsupported file format"
      end
    end

    # GET /admin/database/backup
    def backup
      timestamp = Time.current.strftime("%Y%m%d_%H%M%S")
      db_name = ActiveRecord::Base.connection.current_database
      backup_dir = Rails.root.join("tmp", "backups")
      FileUtils.mkdir_p(backup_dir)

      backup_file = backup_dir.join("#{db_name}_#{timestamp}.sql")

      # Use pg_dump to create backup
      db_config = ActiveRecord::Base.connection_db_config.configuration_hash
      env = {
        "PGPASSWORD" => db_config[:password].to_s
      }

      cmd = [
        "pg_dump",
        "-h", (db_config[:host] || "localhost").to_s,
        "-p", (db_config[:port] || 5432).to_s,
        "-U", db_config[:username].to_s,
        "-d", db_name.to_s,
        "-f", backup_file.to_s,
        "--no-owner",
        "--no-acl"
      ]

      # Pass arguments separately so no shell parses them.
      success = system(env, *cmd)

      if success && File.exist?(backup_file)
        send_file backup_file,
          filename: "#{db_name}_#{timestamp}.sql",
          type: "application/sql",
          disposition: "attachment"
      else
        redirect_to admin_database_path, alert: "Backup failed"
      end
    end

    private

    # Table name => model class, built only from the app's own models.
    # A table name from the request is looked up here and never turned into
    # a constant, so it can't load an arbitrary class.
    def exportable_models
      @exportable_models ||= begin
        Rails.application.eager_load! unless Rails.application.config.eager_load
        ApplicationRecord.descendants
          .reject(&:abstract_class?)
          .select(&:table_exists?)
          .index_by(&:table_name)
      end
    end

    def model_for_table(table)
      exportable_models[table.to_s]
    end

    def export_sql(table = nil)
      timestamp = Time.current.strftime("%Y%m%d_%H%M%S")
      db_name = ActiveRecord::Base.connection.current_database
      filename = table ? "#{table}_#{timestamp}.sql" : "#{db_name}_#{timestamp}.sql"

      sql_content = if table
        export_table_sql(table)
      else
        export_full_sql
      end

      send_data sql_content,
        filename: filename,
        type: "application/sql",
        disposition: "attachment"
    end

    def export_csv(table)
      unless table
        redirect_to admin_database_path, alert: "Table name required for CSV export"
        return
      end

      model_class = model_for_table(table)
      return redirect_to(admin_database_path, alert: "Invalid table name") unless model_class

      csv_data = generate_csv(model_class)

      send_data csv_data,
        filename: "#{model_class.table_name}_#{Time.current.strftime('%Y%m%d_%H%M%S')}.csv",
        type: "text/csv",
        disposition: "attachment"
    end

    def export_json(table)
      unless table
        redirect_to admin_database_path, alert: "Table name required for JSON export"
        return
      end

      model_class = model_for_table(table)
      return redirect_to(admin_database_path, alert: "Invalid table name") unless model_class

      data = model_class.all.as_json

      send_data JSON.pretty_generate(data),
        filename: "#{model_class.table_name}_#{Time.current.strftime('%Y%m%d_%H%M%S')}.json",
        type: "application/json",
        disposition: "attachment"
    end

    def export_table_sql(table)
      model_class = model_for_table(table)
      return "-- Error: Invalid table name" unless model_class

      connection = model_class.connection
      quoted_table = connection.quote_table_name(model_class.table_name)

      sql = "-- Export of #{model_class.table_name} table\n"
      sql += "-- Generated at #{Time.current}\n\n"

      model_class.all.each do |record|
        columns = record.attributes.keys.map { |c| connection.quote_column_name(c) }.join(", ")
        values = record.attributes.values.map { |v| connection.quote(v) }.join(", ")
        sql += "INSERT INTO #{quoted_table} (#{columns}) VALUES (#{values});\n"
      end

      sql
    end

    def export_full_sql
      sql = "-- Full database export\n"
      sql += "-- Generated at #{Time.current}\n\n"

      # Tables without a model (and Rails' internal tables) are skipped.
      exportable_models.keys.sort.each do |table|
        sql += "\n-- Table: #{table}\n"
        sql += export_table_sql(table)
      end

      sql
    end

    def generate_csv(model_class)
      require "csv"

      CSV.generate(headers: true) do |csv|
        # Header row
        csv << model_class.column_names

        # Data rows
        model_class.find_each do |record|
          csv << model_class.column_names.map { |col| record.send(col) }
        end
      end
    end

    def import_sql(file)
      # For security, we'll just show a message
      # Actual SQL import should be done via command line
      redirect_to admin_database_path,
        notice: "SQL import must be done via command line: psql -U postgres -d #{ActiveRecord::Base.connection.current_database} < #{file.original_filename}"
    end

    def import_csv(file)
      table = params[:table]
      unless table
        redirect_to admin_database_path, alert: "Table name required for CSV import"
        return
      end

      begin
        model_class = model_for_table(table)
        unless model_class
          redirect_to admin_database_path, alert: "Invalid table name"
          return
        end

        require "csv"

        csv_content = file.read
        rows = CSV.parse(csv_content, headers: true)

        imported = 0
        rows.each do |row|
          model_class.create!(row.to_h)
          imported += 1
        end

        redirect_to admin_database_path, notice: "Successfully imported #{imported} records into #{table}"
      rescue => e
        redirect_to admin_database_path, alert: "Import failed: #{e.message}"
      end
    end

    def database_size
      sql = "SELECT pg_size_pretty(pg_database_size(current_database()))"
      ActiveRecord::Base.connection.execute(sql).first["pg_size_pretty"]
    rescue
      "Unknown"
    end

    def table_statistics
      stats = []
      ActiveRecord::Base.connection.tables.sort.each do |table|
        next if table == "schema_migrations" || table == "ar_internal_metadata"

        begin
          # Use quote_table_name to prevent SQL injection
          quoted_table = ActiveRecord::Base.connection.quote_table_name(table)
          count = ActiveRecord::Base.connection.execute("SELECT COUNT(*) FROM #{quoted_table}").first["count"]

          # For size, we use quote for the string literal
          quoted_table_str = ActiveRecord::Base.connection.quote(table)
          size = ActiveRecord::Base.connection.execute("SELECT pg_size_pretty(pg_total_relation_size(#{quoted_table_str}))").first["pg_size_pretty"]

          stats << {
            name: table,
            count: count.to_i,
            size: size
          }
        rescue
          # Skip if query fails
        end
      end
      stats
    end

    def list_backups
      backup_dir = Rails.root.join("tmp", "backups")
      return [] unless Dir.exist?(backup_dir)

      Dir.glob(backup_dir.join("*.sql")).map do |file|
        {
          name: File.basename(file),
          size: File.size(file),
          created_at: File.mtime(file)
        }
      end.sort_by { |b| b[:created_at] }.reverse.first(10)
    end
  end
end
