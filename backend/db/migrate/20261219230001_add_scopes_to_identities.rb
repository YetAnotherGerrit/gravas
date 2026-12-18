class AddScopesToIdentities < ActiveRecord::Migration[8.1]
  def change
    # OAuth scopes the forge granted (GitLab: "read_user read_api", plus "api"
    # once a project admin grants write access for webhooks).
    add_column :identities, :scopes, :string
  end
end
