require "rails_helper"

RSpec.describe MarkdownRenderer do
  it "renders GFM" do
    html = described_class.render("**bold**\n\n- [x] done\n\n| a |\n|---|\n| 1 |")
    expect(html).to include("<strong>bold</strong>", "<table>", 'type="checkbox"')
  end

  it "never emits raw HTML from the source (it is shown escaped)" do
    html = described_class.render("<script>alert(1)</script><img src=x onerror=alert(1)> <b onclick=x>hi</b>")
    fragment = Nokogiri::HTML5.fragment(html)
    expect(fragment.css("script, img, b")).to be_empty
    expect(fragment.text).to include("<script>alert(1)</script>")
  end

  it "neutralizes javascript: links and hardens external ones" do
    html = described_class.render("[a](javascript:alert(1)) [b](https://example.org)")
    expect(html).not_to include("javascript:")
    expect(html).to include('rel="nofollow noopener noreferrer"', 'target="_blank"')
  end

  it "keeps only https images, lazy and without referrer" do
    html = described_class.render("![a](http://insecure.example/a.png) ![b](https://img.example/b.png)")
    expect(html).not_to include("insecure.example")
    expect(html).to include('src="https://img.example/b.png"', 'loading="lazy"', 'referrerpolicy="no-referrer"')
  end

  it "returns nil for empty bodies" do
    expect(described_class.render(nil)).to be_nil
    expect(described_class.render("  ")).to be_nil
  end
end
