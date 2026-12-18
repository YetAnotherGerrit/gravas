# Append-only record of security-relevant actions, shown in the admin audit view.
class AuditEvent < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :subject, polymorphic: true, optional: true

  before_update { raise ActiveRecord::ReadOnlyRecord }
  before_destroy { raise ActiveRecord::ReadOnlyRecord }

  def self.record!(action, actor: nil, subject: nil, ip: nil, **data)
    create!(action:, actor:, subject:, ip:, data:)
  end
end
