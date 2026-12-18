# Materialized board membership: issues matching the board's filter, minus
# exclusions. Rebuilt by BoardMaterializer on issue sync and filter changes.
class BoardIssue < ApplicationRecord
  belongs_to :board
  belongs_to :issue
end
