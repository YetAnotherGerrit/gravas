# First-run setup state and the setup code that protects the wizard.
#
# Setup is required until there is an enabled forge to log in with and an
# instance admin. The code is derived from SECRET_KEY_BASE, so every replica
# knows it without shared state; it is printed in the web logs while setup is
# required and shown by `bin/rails gravas:setup_code`.
module Setup
  ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".freeze # no 0/O, 1/I

  def self.required?
    !ForgeInstance.enabled.exists? || !User.instance_admins.exists?
  end

  def self.state
    { required: required?, forge_configured: ForgeInstance.enabled.exists?, admin_exists: User.instance_admins.exists? }
  end

  # 20 characters from a 32-letter alphabet: 100 bits, shown as XXXXX-XXXXX-XXXXX-XXXXX.
  def self.code
    bytes = OpenSSL::HMAC.digest("SHA256", Rails.application.secret_key_base, "gravas/setup-code")
    chars = bytes.bytes.first(20).map { |b| ALPHABET[b % ALPHABET.size] }.join
    chars.scan(/.{5}/).join("-")
  end

  def self.valid_code?(input)
    normalize = ->(s) { s.to_s.upcase.gsub(/[^A-Z0-9]/, "") }
    ActiveSupport::SecurityUtils.secure_compare(normalize.call(input), normalize.call(code))
  end
end
