class CreateAuditEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_events do |t|
      t.references :actor, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.references :subject, polymorphic: true
      t.jsonb :data, null: false, default: {}
      t.string :ip
      t.datetime :created_at, null: false
    end
    add_index :audit_events, [ :action, :created_at ]
  end
end
