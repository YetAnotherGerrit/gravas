# A pair a voter chose not to decide; hidden on every board of the project
# until the project's "ask again after" interval has passed.
class Skip < ApplicationRecord
  belongs_to :project
  belongs_to :voter, class_name: "User"
end
