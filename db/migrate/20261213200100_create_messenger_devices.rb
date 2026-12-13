class CreateMessengerDevices < ActiveRecord::Migration[8.0]
  def change
    create_table :messenger_devices do |t|
      t.references :messenger, null: false, foreign_key: { on_delete: :cascade }
      t.string :token, null: false
      t.string :platform, null: false, default: "android"
      t.string :app_version
      t.datetime :last_seen_at
      t.timestamps
    end

    add_index :messenger_devices, :token, unique: true
  end
end
