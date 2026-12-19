class CreateVoterRulesAndBoardVersions < ActiveRecord::Migration[8.1]
  def up
    # Who may vote is decided per project (votes are shared by its boards):
    # {"mode": "logged_in"|"members"|"invited", "min_account_age_days": 30}
    add_column :projects, :voter_policy, :jsonb, null: false, default: { "mode" => "logged_in" }
    remove_column :boards, :voter_policy

    # Invite list for mode "invited". By forge login, so people can be
    # invited before they first log in to Gravas.
    create_table :project_invites do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :forge_instance, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :login, null: false # stored lowercase
      t.references :added_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.datetime :created_at, null: false
    end
    add_index :project_invites, %i[project_id forge_instance_id login], unique: true

    # Every saved state of a board's settings, for history and revert.
    create_table :board_config_versions do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :number, null: false
      t.jsonb :config, null: false
      t.jsonb :changed_keys, null: false, default: []
      t.integer :reverted_from
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.datetime :created_at, null: false
    end
    add_index :board_config_versions, %i[board_id number], unique: true

    execute <<~SQL
      INSERT INTO board_config_versions (board_id, number, config, changed_keys, created_at)
      SELECT id, 1, jsonb_build_object(
        'name', name, 'filter', filter, 'coverage_k', coverage_k, 'algorithm', algorithm,
        'algo_params', algo_params, 'decay_half_life_days', decay_half_life_days, 'visibility', visibility
      ), '[]'::jsonb, created_at FROM boards
    SQL
  end

  def down
    drop_table :board_config_versions
    drop_table :project_invites
    add_column :boards, :voter_policy, :jsonb, null: false, default: { "mode" => "logged_in" }
    remove_column :projects, :voter_policy
  end
end
