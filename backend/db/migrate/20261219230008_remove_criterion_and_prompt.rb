# Votes belong to the project, not to a (project, criterion): every board of a
# project shares them, and the question voters answer is a fixed, translated
# text instead of a per-board prompt.
class RemoveCriterionAndPrompt < ActiveRecord::Migration[8.1]
  def up
    # A voter may have decided the same pair under several criteria; keep the
    # newest decision active, like a re-vote would.
    execute <<~SQL
      UPDATE votes SET superseded_at = now()
      FROM (
        SELECT id, row_number() OVER (
          PARTITION BY project_id, voter_id, issue_low_id, issue_high_id ORDER BY created_at DESC, id DESC
        ) AS position
        FROM votes WHERE superseded_at IS NULL AND voided_at IS NULL
      ) ranked
      WHERE votes.id = ranked.id AND ranked.position > 1
    SQL

    remove_index :votes, name: "index_votes_active_pair"
    remove_index :votes, name: "index_votes_active_by_criterion"
    remove_column :votes, :criterion_key
    add_index :votes, %i[project_id voter_id issue_low_id issue_high_id], unique: true,
      where: "superseded_at IS NULL AND voided_at IS NULL", name: "index_votes_active_pair"
    add_index :votes, %i[project_id created_at], where: "superseded_at IS NULL AND voided_at IS NULL",
      name: "index_votes_active_by_project"

    remove_index :boards, name: "index_boards_on_project_id_and_criterion_key"
    remove_column :boards, :criterion_key
    remove_column :boards, :prompt
  end

  def down
    add_column :boards, :prompt, :text, null: false, default: "Which of these should we tackle first?"
    add_column :boards, :criterion_key, :string, null: false, default: "default"
    add_index :boards, %i[project_id criterion_key]

    remove_index :votes, name: "index_votes_active_by_project"
    remove_index :votes, name: "index_votes_active_pair"
    add_column :votes, :criterion_key, :string, null: false, default: "default"
    add_index :votes, %i[project_id criterion_key voter_id issue_low_id issue_high_id], unique: true,
      where: "superseded_at IS NULL AND voided_at IS NULL", name: "index_votes_active_pair"
    add_index :votes, %i[project_id criterion_key created_at],
      where: "superseded_at IS NULL AND voided_at IS NULL", name: "index_votes_active_by_criterion"
  end
end
