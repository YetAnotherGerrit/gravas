class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :projects, :slug, unique: true

    create_table :project_repositories do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }
      t.references :repository, null: false, foreign_key: true
      t.references :added_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :project_repositories, [ :project_id, :repository_id ], unique: true

    create_table :project_memberships do |t|
      t.references :project, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :role, null: false, default: "admin"
      t.timestamps
    end
    add_index :project_memberships, [ :project_id, :user_id ], unique: true
  end
end
