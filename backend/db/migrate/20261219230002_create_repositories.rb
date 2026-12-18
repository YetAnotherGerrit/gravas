class CreateRepositories < ActiveRecord::Migration[8.1]
  def change
    # One row per forge repository, shared by all projects that link it.
    create_table :repositories do |t|
      t.references :forge_instance, null: false, foreign_key: true
      t.string :forge_repo_id, null: false
      t.string :full_path, null: false             # "owner/name", GitLab path_with_namespace
      t.string :html_url, null: false
      t.boolean :private, null: false, default: false
      t.bigint :installation_id                    # GitHub App installation
      t.references :connected_by, foreign_key: { to_table: :identities, on_delete: :nullify } # GitLab API token
      t.string :webhook_id                         # GitLab project hook
      t.text :webhook_secret                       # encrypted, GitLab only
      t.datetime :synced_until                     # max forge updated_at seen
      t.string :sync_etag
      t.datetime :last_synced_at
      t.datetime :last_full_sync_at
      t.string :sync_status, null: false, default: "pending" # pending | ok | error
      t.text :sync_error
      t.timestamps
    end
    add_index :repositories, [ :forge_instance_id, :forge_repo_id ], unique: true
  end
end
