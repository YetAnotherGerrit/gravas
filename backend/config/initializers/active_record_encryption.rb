# Keys for encrypted attributes (OAuth tokens, client secrets, the GitHub App key).
# Derived from SECRET_KEY_BASE so operators manage one secret. Changing
# SECRET_KEY_BASE makes stored tokens unreadable: users log in again and forge
# credentials have to be re-entered in the instance admin.
key_generator = Rails.application.key_generator
derive = ->(purpose) { key_generator.generate_key("gravas/active_record_encryption/#{purpose}", 32).unpack1("H*") }

ActiveRecord::Encryption.configure(
  primary_key: derive.call("primary_key"),
  deterministic_key: derive.call("deterministic_key"),
  key_derivation_salt: derive.call("key_derivation_salt")
)
