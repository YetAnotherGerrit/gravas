class Rating < ApplicationRecord
  belongs_to :rating_snapshot
  belongs_to :issue
end
