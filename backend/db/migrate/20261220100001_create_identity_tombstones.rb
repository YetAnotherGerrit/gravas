# A deleted account keeps its votes under the anonymized user; each of its
# forge identities is replaced by a keyed hash (HMAC of "host:forge_uid"), so
# signing up again with the same forge account cannot vote twice on a pair.
class CreateIdentityTombstones < ActiveRecord::Migration[8.1]
  def change
    create_table :identity_tombstones do |t|
      t.string :uid_hmac, null: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :expires_at
      t.datetime :created_at, null: false
    end
    add_index :identity_tombstones, :uid_hmac
    add_index :identity_tombstones, :expires_at, where: "expires_at IS NOT NULL"
  end
end
