class WritebackState < ApplicationRecord
  belongs_to :board
  belongs_to :issue

  # Field name => value as written ({} when no field was written).
  def field_values = { rank_field => rank, rating_field => rating }.reject { |name, value| name.nil? || value.nil? }
end
