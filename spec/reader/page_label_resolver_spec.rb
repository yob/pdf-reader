# typed: false
# coding: utf-8

describe PDF::Reader::PageLabelResolver do
  # The labels of a document with page_count pages, whose PageLabels tree holds nums
  def labels_for(nums, page_count = 1)
    pages = (1..page_count).map { |i| PDF::Reader::Reference.new(10 + i, 0) }
    objects = double(
      "objects", :trailer => { :Root => { :PageLabels => { :Nums => nums } } },
      :page_references => pages
    )
    allow(objects).to receive(:deref) { |obj| obj }
    allow(objects).to receive(:deref_hash) { |obj| obj.is_a?(Hash) ? obj : nil }
    allow(objects).to receive(:deref_array) { |obj| obj.is_a?(Array) ? obj : nil }
    allow(objects).to receive(:deref_integer) { |obj| obj.is_a?(Integer) ? obj : nil }
    PDF::Reader::PageLabelResolver.new(objects).labels
  end

  def label_for(range)
    labels_for([0, range]).first
  end

  it "writes roman numerals, using subtraction for 4 and 9" do
    labels = [4, 9, 14, 40, 90, 400, 1994].map { |n| label_for(:S => :R, :St => n) }
    expect(labels).to eq(%w[IV IX XIV XL XC CD MCMXCIV])
    expect(label_for(:S => :r, :St => 49)).to eq("xlix")
  end

  it "repeats letters once the alphabet runs out" do
    labels = [1, 26, 27, 52, 53].map { |n| label_for(:S => :A, :St => n) }
    expect(labels).to eq(%w[A Z AA ZZ AAA])
    expect(label_for(:S => :a, :St => 28)).to eq("bb")
  end

  it "uses only the prefix when the range has no numbering style" do
    expect(labels_for([0, { :P => "Cover" }], 2)).to eq(%w[Cover Cover])
  end

  it "numbers pages before the first range by their position in the file" do
    expect(labels_for([2, { :S => :r }], 4)).to eq(%w[1 2 i ii])
  end
end
