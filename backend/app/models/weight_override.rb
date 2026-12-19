# A project admin's fixed vote weight for one user; wins over role weights.
# 0 means the user's votes are ignored in the ranking.
class WeightOverride < ApplicationRecord
  belongs_to :project
  belongs_to :user
  belongs_to :set_by, class_name: "User", optional: true

  validates :weight, numericality: { in: 0..100 }
end
