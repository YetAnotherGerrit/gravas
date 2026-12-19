class AddIssueTypeColorToIssues < ActiveRecord::Migration[8.1]
  def change
    add_column :issues, :issue_type_color, :string # "#rrggbb"; GitHub issue types only
  end
end
