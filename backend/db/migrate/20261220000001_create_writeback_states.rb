# What write-back last put on each issue per board (bucket label, rank and
# rating field values), so later runs send only changes and can clean up.
class CreateWritebackStates < ActiveRecord::Migration[8.1]
  def change
    create_table :writeback_states do |t|
      t.references :board, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :issue, null: false, foreign_key: { on_delete: :cascade }
      t.string :label
      t.string :rank_field
      t.integer :rank
      t.string :rating_field
      t.integer :rating
      t.string :node_id # GitHub GraphQL id of the issue, for field writes
      t.datetime :updated_at, null: false
    end
    add_index :writeback_states, %i[board_id issue_id], unique: true

    add_column :boards, :writeback_ran_at, :datetime
    add_column :boards, :writeback_error, :text
  end
end
