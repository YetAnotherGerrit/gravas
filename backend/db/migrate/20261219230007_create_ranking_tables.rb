class CreateRankingTables < ActiveRecord::Migration[8.1]
  def change
    # A computed ranking of one board. "live" is what the ranking view shows;
    # a new one is built next to it and swapped in.
    create_table :rating_snapshots do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }
      t.string :kind, null: false, default: "live"
      t.string :algorithm, null: false
      t.jsonb :params, null: false, default: {}
      t.integer :votes_count, null: false, default: 0
      t.bigint :vote_watermark
      t.float :confidence, null: false, default: 0.0
      t.integer :duration_ms
      t.datetime :computed_at, null: false
    end

    create_table :ratings do |t|
      t.references :rating_snapshot, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :issue_id, null: false
      t.float :score, null: false
      t.float :uncertainty, null: false
      t.integer :rank, null: false
      t.integer :matches, null: false, default: 0
    end
    add_index :ratings, %i[rating_snapshot_id rank]
    add_index :ratings, %i[rating_snapshot_id issue_id], unique: true

    add_reference :boards, :live_snapshot, foreign_key: { to_table: :rating_snapshots, on_delete: :nullify }, index: false
    add_column :boards, :recompute_requested_at, :datetime

    # Forge permission of a user on a repository (none|read|triage|write|maintain|admin),
    # refreshed by RoleSyncJob. Drives vote weights and access to private issues.
    create_table :repository_permissions do |t|
      t.references :repository, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :role, null: false
      t.datetime :synced_at, null: false
    end
    add_index :repository_permissions, %i[repository_id user_id], unique: true
    add_column :users, :roles_synced_at, :datetime

    # Vote weight per role, e.g. {"admin": 3, "write": 2}; missing roles weigh 1.
    add_column :projects, :role_weights, :jsonb, null: false, default: {}

    create_table :weight_overrides do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.decimal :weight, precision: 6, scale: 3, null: false
      t.references :set_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
    end
    add_index :weight_overrides, %i[project_id user_id], unique: true
  end
end
