class RatingSnapshot < ApplicationRecord
  belongs_to :board
  has_many :ratings, dependent: :delete_all
end
