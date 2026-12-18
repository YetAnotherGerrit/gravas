require "rails_helper"

RSpec.describe Setup do
  it "derives a stable, readable code" do
    expect(described_class.code).to match(/\A([A-HJ-NP-Z2-9]{5}-){3}[A-HJ-NP-Z2-9]{5}\z/)
    expect(described_class.code).to eq(described_class.code)
  end

  it "accepts the code regardless of case, spaces and dashes" do
    code = described_class.code
    expect(described_class.valid_code?(" #{code.downcase.delete('-')} ")).to be(true)
    expect(described_class.valid_code?("AAAAA-AAAAA-AAAAA-AAAAA")).to be(false)
    expect(described_class.valid_code?(nil)).to be(false)
  end

  it "is required until an enabled forge and an admin exist" do
    expect(described_class.required?).to be(true)
    create(:forge_instance)
    expect(described_class.required?).to be(true)
    create(:user, :admin)
    expect(described_class.required?).to be(false)
    ForgeInstance.update_all(enabled: false)
    expect(described_class.required?).to be(true)
  end
end
