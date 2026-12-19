# A pair a voter chose not to decide on one board.
class Skip < ApplicationRecord
  belongs_to :board
  belongs_to :voter, class_name: "User"
end
