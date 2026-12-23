# typed: false
# coding: utf-8

describe PDF::Reader::TextRunMerger, ".merge" do
  # one glyph per run, as PageTextReceiver draws them
  def glyph(x, y, text, font_size = 12, width = 6)
    PDF::Reader::TextRun.new(x, y, width, font_size, text)
  end

  let(:result) { PDF::Reader::TextRunMerger.merge(runs) }

  context "when a glyph from another baseline is drawn between two glyphs" do
    let(:runs) { [glyph(10, 20, "H"), glyph(16, 17, "2", 8, 4), glyph(20, 20, "O")] }

    it "doesn't merge the glyphs either side of it" do
      expect(result.map(&:text)).to match_array(["H", "2", "O"])
    end
  end

  context "when a glyph in another size touches the end of a run" do
    let(:runs) { [glyph(10, 20, "a"), glyph(15.9, 20, "m", 9), glyph(22, 20, "b")] }

    it "doesn't merge the glyphs either side of it" do
      expect(result.map(&:text)).to match_array(["a", "m", "b"])
    end
  end

  context "when a narrow glyph is drawn at the end of a word" do
    let(:runs) { [glyph(10, 20, "r"), glyph(16, 20, "'", 12, 2), glyph(18, 20, "s")] }

    it "keeps the word in one run" do
      expect(result.map(&:text)).to eq(["r's"])
    end
  end

  context "when lines of text are set so close together that they overlap a little" do
    let(:runs) { [glyph(10, 20, "A"), glyph(15, 10, "c"), glyph(16.5, 20, "B")] }

    it "merges each line's glyphs" do
      expect(result.map(&:text)).to match_array(["AB", "c"])
    end
  end
end
