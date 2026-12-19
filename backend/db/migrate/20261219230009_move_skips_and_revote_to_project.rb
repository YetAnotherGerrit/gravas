# Votes are per project, so skips and the "ask again after" interval are too.
class MoveSkipsAndRevoteToProject < ActiveRecord::Migration[8.1]
  def up
    add_reference :skips, :project, foreign_key: { on_delete: :cascade }, index: false
    execute "UPDATE skips SET project_id = boards.project_id FROM boards WHERE boards.id = skips.board_id"
    # One skip per voter and pair in a project: keep the newest.
    execute <<~SQL
      DELETE FROM skips USING (
        SELECT id, row_number() OVER (
          PARTITION BY project_id, voter_id, issue_low_id, issue_high_id ORDER BY created_at DESC, id DESC
        ) AS position FROM skips
      ) ranked
      WHERE skips.id = ranked.id AND ranked.position > 1
    SQL
    change_column_null :skips, :project_id, false
    remove_index :skips, name: "index_skips_unique_pair"
    remove_reference :skips, :board, foreign_key: { on_delete: :cascade }, index: false
    add_index :skips, %i[project_id voter_id issue_low_id issue_high_id], unique: true, name: "index_skips_unique_pair"

    # Keep the longest interval any board of the project had.
    add_column :projects, :revote_after_days, :integer
    execute <<~SQL
      UPDATE projects SET revote_after_days = sub.days
      FROM (SELECT project_id, MAX(revote_after_days) AS days FROM boards GROUP BY project_id) sub
      WHERE sub.project_id = projects.id
    SQL
    remove_column :boards, :revote_after_days
  end

  def down
    add_column :boards, :revote_after_days, :integer
    execute "UPDATE boards SET revote_after_days = projects.revote_after_days FROM projects WHERE projects.id = boards.project_id"
    remove_column :projects, :revote_after_days

    remove_index :skips, name: "index_skips_unique_pair"
    add_reference :skips, :board, foreign_key: { on_delete: :cascade }, index: false
    execute <<~SQL
      UPDATE skips SET board_id = (SELECT MIN(id) FROM boards WHERE boards.project_id = skips.project_id)
    SQL
    execute "DELETE FROM skips WHERE board_id IS NULL"
    change_column_null :skips, :board_id, false
    remove_reference :skips, :project, foreign_key: { on_delete: :cascade }, index: false
    add_index :skips, %i[board_id voter_id issue_low_id issue_high_id], unique: true, name: "index_skips_unique_pair"
  end
end
