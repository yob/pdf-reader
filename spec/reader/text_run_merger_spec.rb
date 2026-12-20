# typed: false
# coding: utf-8

describe PDF::Reader::TextRunMerger, ".merge" do
  # one glyph per run, as PageTextReceiver draws them
  def glyph(x, y, text, font_size = 12, width = 6)
    PDF::Reader::TextRun.new(x, y, width, font_size, text)
  end

  let(:result) { PDF::Reader::TextRunMerger.merge(runs) }

  context "when glyphs on one line have baselines either side of a whole number" do
    let(:runs) { [glyph(10, 20.0001, "A"), glyph(16, 19.9999, "B")] }

    it "merges them" do
      expect(result.map(&:text)).to eq(["AB"])
    end
  end

  context "when same-sized glyphs have baselines 0.7pt apart" do
    let(:runs) { [glyph(10, 20, "A"), glyph(16, 19.3, "B")] }

    it "keeps them apart" do
      expect(result.map(&:text)).to match_array(["A", "B"])
    end
  end

  context "when glyphs of slightly different sizes share a baseline" do
    let(:runs) { [glyph(10, 20, "A", 12), glyph(16, 20, "B", 13)] }

    it "merges them" do
      expect(result.map(&:text)).to eq(["AB"])
    end
  end

  context "when a smaller glyph is raised after its text, like a superscript" do
    let(:runs) { [glyph(10, 20, "x"), glyph(16, 25, "2", 8, 4)] }

    it "merges it into a run on the text's baseline and at its size" do
      expect(result.map(&:text)).to eq(["x2"])
      expect(result.first.y).to eq(20)
      expect(result.first.font_size).to eq(12)
    end
  end

  context "when a superscript comes before its text, like a footnote marker" do
    let(:runs) { [glyph(10, 25, "3", 8, 4), glyph(14, 20, "Note", 12, 24)] }

    it "merges it into a run on the text's baseline and at its size" do
      expect(result.map(&:text)).to eq(["3Note"])
      expect(result.first.y).to eq(20)
      expect(result.first.font_size).to eq(12)
    end
  end

  context "when a glyph is less than half the size of the text next to it" do
    let(:runs) { [glyph(10, 20, "A", 12), glyph(16, 20, "B", 5, 3)] }

    it "keeps them apart" do
      expect(result.map(&:text)).to match_array(["A", "B"])
    end
  end

  context "when a space after some text is drawn in a larger font" do
    let(:runs) { [glyph(10, 20, "Note", 8, 16), glyph(26, 20, " ", 12, 3)] }

    it "keeps the size of the text" do
      expect(result.map(&:font_size)).to eq([8])
    end
  end

  context "when a glyph from another baseline is drawn in the gap between two runs" do
    let(:runs) { [glyph(10, 20, "A"), glyph(17, 18.5, "="), glyph(24, 20, "B")] }

    it "doesn't merge the runs either side of it" do
      expect(result.map(&:text)).to match_array(["A", "=", "B"])
    end
  end

  context "when two lines of small text sit beside one line of larger text" do
    let(:runs) {
      [
        glyph(10, 104, "a", 8, 5), glyph(15, 104, "b", 8, 5),
        glyph(10, 96, "c", 8, 5), glyph(15, 96, "d", 8, 5),
        glyph(200, 100, "X", 11),
      ]
    }

    it "keeps each line's glyphs together" do
      expect(result.map(&:text)).to match_array(["ab", "cd", "X"])
    end
  end
end
