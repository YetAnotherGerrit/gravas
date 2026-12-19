class CreateVotes < ActiveRecord::Migration[8.1]
  def change
    # Votes belong to (project, criterion), not to a board: boards that share a
    # criterion share votes. issue_low_id < issue_high_id; outcome names the
    # winner (low|high) or tie.
    create_table :votes do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :criterion_key, null: false
      t.references :issue_low, null: false, foreign_key: { to_table: :issues, on_delete: :cascade }
      t.references :issue_high, null: false, foreign_key: { to_table: :issues, on_delete: :cascade }
      t.string :outcome, null: false
      t.references :voter, null: false, foreign_key: { to_table: :users }, index: false
      t.references :origin_board, foreign_key: { to_table: :boards, on_delete: :nullify }, index: false
      t.string :matchup_nonce, null: false, index: { unique: true }
      t.datetime :created_at, null: false
      t.datetime :superseded_at
      t.datetime :voided_at
      t.string :void_reason
    end
    add_check_constraint :votes, "issue_low_id < issue_high_id", name: "votes_pair_ordered"
    add_check_constraint :votes, "outcome IN ('low', 'high', 'tie')", name: "votes_outcome_valid"
    add_index :votes, %i[project_id criterion_key voter_id issue_low_id issue_high_id], unique: true,
      where: "superseded_at IS NULL AND voided_at IS NULL", name: "index_votes_active_pair"
    add_index :votes, %i[project_id criterion_key created_at],
      where: "superseded_at IS NULL AND voided_at IS NULL", name: "index_votes_active_by_criterion"
    add_index :votes, %i[voter_id created_at]

    # A skipped pair stays out of that voter's queue on that board until it is
    # eligible again.
    create_table :skips do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :voter, null: false, foreign_key: { to_table: :users, on_delete: :cascade }, index: false
      t.bigint :issue_low_id, null: false
      t.bigint :issue_high_id, null: false
      t.datetime :created_at, null: false
    end
    add_index :skips, %i[board_id voter_id issue_low_id issue_high_id], unique: true, name: "index_skips_unique_pair"
  end
end
