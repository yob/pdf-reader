# typed: false
# coding: utf-8

describe PDF::Reader::CidWidths, "#initilize" do
  context "with an empty array" do
    subject { PDF::Reader::CidWidths.new(500, [])}

    it "returns the default width" do
      expect(subject[1]).to eq(500)
    end
  end

  context "with an array using the first form" do
    subject { PDF::Reader::CidWidths.new(500, [1, [10, 20, 30]])}

    it "returns correct width for index 1" do
      expect(subject[1]).to eq(10)
    end

    it "returns correct width for index 2" do
      expect(subject[2]).to eq(20)
    end

    it "returns correct width for index 3" do
      expect(subject[3]).to eq(30)
    end

    it "returns correct width for index 4" do
      expect(subject[4]).to eq(500)
    end
  end

  context "with an array using the second form" do
    subject { PDF::Reader::CidWidths.new(500, [1, 3, 10])}

    it "returns correct width for index 1" do
      expect(subject[1]).to eq(10)
    end

    it "returns correct width for index 2" do
      expect(subject[2]).to eq(10)
    end

    it "returns correct width for index 3" do
      expect(subject[3]).to eq(10)
    end

    it "returns correct width for index 4" do
      expect(subject[4]).to eq(500)
    end

    context "and the range covers a single number" do
      subject { PDF::Reader::CidWidths.new(500, [3, 3, 10])}

      it "returns correct width for index 3" do
        expect(subject[3]).to eq(10)
      end
    end

    context "and the range is enormous" do
      subject { PDF::Reader::CidWidths.new(500, [0, 2_000_000_000, 10])}

      it "returns widths without expanding the range" do
        expect(subject[0]).to eq(10)
        expect(subject[2_000_000_000]).to eq(10)
        expect(subject[2_000_000_001]).to eq(500)
      end
    end
  end

  context "with overlapping entries" do
    it "uses a later range over an earlier single width" do
      widths = PDF::Reader::CidWidths.new(500, [2, [10, 20, 30], 3, 5, 40])
      expect([widths[2], widths[3], widths[4], widths[5]]).to eq([10, 40, 40, 40])
    end

    it "uses a later single width over an earlier range" do
      widths = PDF::Reader::CidWidths.new(500, [3, 5, 40, 2, [10, 20, 30]])
      expect([widths[2], widths[3], widths[4], widths[5]]).to eq([10, 20, 30, 40])
    end

    it "uses the later of two overlapping ranges" do
      widths = PDF::Reader::CidWidths.new(500, [1, 10, 40, 4, 6, 50])
      expect([widths[3], widths[4], widths[6], widths[7]]).to eq([40, 50, 50, 40])
    end
  end

  context "with widths that aren't integers" do
    it "casts them to numbers" do
      widths = PDF::Reader::CidWidths.new(500, [1, ["10", nil], 3, 4, 10.5])
      expect([widths[1], widths[2], widths[3]]).to eq([10.0, 0, 10.5])
    end
  end

  describe "#fetch" do
    subject { PDF::Reader::CidWidths.new(500, [1, 3, 10])}

    it "returns explicit widths" do
      expect(subject.fetch(2)).to eq(10)
    end

    it "behaves like Hash#fetch for widths the array doesn't define" do
      expect { subject.fetch(4) }.to raise_error(KeyError)
      expect(subject.fetch(4, 7)).to eq(7)
      expect(subject.fetch(4) { |cid| cid * 2 }).to eq(8)
    end
  end

  context "with an array mixing the first and second form" do
    let!(:widths) {
      [
        1, [10, 20, 30],
        4, 6, 40,
      ]
    }
    subject       { PDF::Reader::CidWidths.new(500, widths)}

    it "returns correct width for index 1" do
      expect(subject[1]).to eq(10)
    end

    it "returns correct width for index 2" do
      expect(subject[2]).to eq(20)
    end

    it "returns correct width for index 3" do
      expect(subject[3]).to eq(30)
    end

    it "returns correct width for index 4" do
      expect(subject[4]).to eq(40)
    end

    it "returns correct width for index 5" do
      expect(subject[5]).to eq(40)
    end

    it "returns correct width for index 6" do
      expect(subject[6]).to eq(40)
    end

    it "returns correct width for index 7" do
      expect(subject[7]).to eq(500)
    end
  end

end
