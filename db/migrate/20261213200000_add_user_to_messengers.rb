class AddUserToMessengers < ActiveRecord::Migration[8.0]
  def change
    add_reference :messengers, :user, foreign_key: true, index: { unique: true }
  end
end
