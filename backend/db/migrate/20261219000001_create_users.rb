class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :name
      t.string :avatar_url
      t.boolean :instance_admin, null: false, default: false
      t.datetime :last_login_at
      # Set when a user is anonymized into a tombstone (account deletion, milestone 8).
      t.datetime :anonymized_at
      t.timestamps
    end
    add_index :users, :instance_admin, where: "instance_admin"
  end
end
