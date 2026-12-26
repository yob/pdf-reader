# typed: false
# coding: utf-8

# integration_spec.rb keeps one top-level context per fixture, with nested contexts
# for each thing we check about that file. New checks for a fixture that already
# has a context belong inside it.
describe "spec/integration_spec.rb" do
  it "uses each fixture in only one context" do
    source = File.read(File.expand_path("integration_spec.rb", __dir__), :encoding => "UTF-8")
    fixtures = source.scan(/pdf_spec_file\(\s*["']([^"']+)["']\s*\)/).flatten
    repeated = fixtures.group_by { |name| name }.select { |_, uses| uses.size > 1 }.keys

    expect(repeated).to(
      be_empty,
      "these fixtures appear in more than one context, merge them into a single " \
      "context per fixture: #{repeated.join(", ")}"
    )
  end
end
