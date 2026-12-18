class CreateIssues < ActiveRecord::Migration[8.1]
  def change
    create_table :issues do |t|
      t.references :repository, null: false, foreign_key: { on_delete: :cascade }
      t.string :forge_issue_id, null: false
      t.integer :number, null: false               # GitHub number / GitLab iid
      t.string :title, null: false
      t.text :body_md
      t.text :body_html                            # sanitized
      t.jsonb :labels, null: false, default: []    # label names
      t.jsonb :label_colors, null: false, default: {} # name => "#rrggbb"
      t.string :issue_type
      t.string :milestone
      t.string :state, null: false                 # open | closed | deleted
      t.jsonb :assignees, null: false, default: [] # logins
      t.string :author
      t.integer :reactions, null: false, default: 0 # thumbs up
      t.string :html_url, null: false
      t.datetime :forge_created_at
      t.datetime :forge_updated_at
      t.datetime :closed_at
      t.timestamps
    end
    add_index :issues, [ :repository_id, :forge_issue_id ], unique: true
    add_index :issues, [ :repository_id, :state ]
    add_index :issues, :labels, using: :gin
    add_index :issues, :assignees, using: :gin
  end
end
