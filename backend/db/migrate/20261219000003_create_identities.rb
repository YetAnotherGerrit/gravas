class CreateIdentities < ActiveRecord::Migration[8.1]
  def change
    create_table :identities do |t|
      t.references :user, null: false, foreign_key: true
      t.references :forge_instance, null: false, foreign_key: true
      t.string :forge_uid, null: false
      t.string :login, null: false
      t.string :name
      t.string :avatar_url
      t.datetime :account_created_at
      t.text :access_token                        # encrypted
      t.text :refresh_token                       # encrypted
      t.datetime :token_expires_at
      t.datetime :refresh_token_expires_at
      t.datetime :last_login_at
      t.timestamps
    end
    add_index :identities, [ :forge_instance_id, :forge_uid ], unique: true
    add_index :identities, [ :forge_instance_id, :login ]
  end
end
