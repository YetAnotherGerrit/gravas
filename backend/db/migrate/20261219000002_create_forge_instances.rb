class CreateForgeInstances < ActiveRecord::Migration[8.1]
  def change
    create_table :forge_instances do |t|
      t.string :kind, null: false                 # "github" | "gitlab"
      t.string :name, null: false                 # shown on the login button
      t.string :base_url, null: false             # https://github.com, https://gitlab.example.org
      t.string :api_url, null: false
      t.boolean :enabled, null: false, default: true
      t.string :client_id, null: false
      t.text :client_secret                       # encrypted
      t.string :scopes                            # OAuth scopes (GitLab)
      # GitHub App
      t.bigint :app_id
      t.string :app_slug
      t.text :private_key                         # encrypted
      t.text :webhook_secret                      # encrypted
      t.timestamps
    end
    add_index :forge_instances, :base_url, unique: true
  end
end
