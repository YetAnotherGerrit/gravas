class CreateBoards < ActiveRecord::Migration[8.1]
  def change
    create_table :boards do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      # Boards in one project with the same criterion share votes.
      t.string :criterion_key, null: false
      t.text :prompt, null: false
      t.jsonb :filter, null: false, default: {}
      # Ranking, voting and output settings (used from milestone 4 on).
      t.string :algorithm, null: false, default: "elo"
      t.jsonb :algo_params, null: false, default: {}
      t.integer :decay_half_life_days
      t.integer :revote_after_days
      t.integer :coverage_k, null: false, default: 3
      t.string :visibility, null: false, default: "voters" # public | voters | admins
      t.jsonb :voter_policy, null: false, default: { mode: "logged_in" }
      t.jsonb :writeback, null: false, default: {}
      t.integer :issues_count, null: false, default: 0
      t.datetime :materialized_at
      t.timestamps
    end
    add_index :boards, [ :project_id, :criterion_key ]

    create_table :board_issues do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :issue, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false
    end
    add_index :board_issues, [ :board_id, :issue_id ], unique: true

    create_table :board_exclusions do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :issue, null: false, foreign_key: { on_delete: :cascade }
      t.references :excluded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :reason
      t.timestamps
    end
    add_index :board_exclusions, [ :board_id, :issue_id ], unique: true
  end
end
