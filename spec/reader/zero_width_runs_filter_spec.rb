# typed: false
# coding: utf-8

describe PDF::Reader::ZeroWidthRunsFilter, ".exclude_zero_width_runs" do
  # one glyph per run, as PageTextReceiver draws them
  def glyph(x, y, text, width = 6)
    PDF::Reader::TextRun.new(x, y, width, 12, text)
  end

  let(:result) { PDF::Reader::ZeroWidthRunsFilter.exclude_zero_width_runs(runs) }

  context "when every run has a width" do
    let(:runs) { [glyph(10, 20, "a"), glyph(16, 20, "b")] }

    it "returns the runs unmodified" do
      expect(result).to eq(runs)
    end
  end

  context "when there's a line feed without a width" do
    let(:runs) { [glyph(10, 20, "a"), glyph(16, 20, "\n", 0), glyph(16, 20, "b")] }

    it "excludes the line feed" do
      expect(result.map(&:text)).to eq(["a", "b"])
    end
  end

  context "when there's combining marks without a width" do
    let(:runs) {
      [
        glyph(10, 20, "ท"), glyph(16, 20, "\u0E35", 0), glyph(16, 22, "\u0E48", 0),
        glyph(16, 20, "น"), glyph(22, 20, "\u0E33", 0),
      ]
    }

    it "adds the marks to the character before them" do
      expect(result.map(&:text)).to eq(["ท\u0E35\u0E48", "น\u0E33"])
    end

    it "doesn't move or widen the character" do
      expect(result.map(&:origin)).to eq([runs[0].origin, runs[3].origin])
      expect(result.map(&:width)).to eq([6, 6])
    end
  end

  context "when combining marks are drawn up to a quarter em from the character before them" do
    let(:runs) { [glyph(10, 20, "a"), glyph(19, 20, "\u0301", 0), glyph(7, 23, "\u0300", 0)] }

    it "adds the marks to the character" do
      expect(result.map(&:text)).to eq(["a\u0301\u0300"])
    end
  end

  context "when combining marks are drawn more than a quarter em from the character before them" do
    let(:runs) {
      [glyph(10, 20, "a"), glyph(19.5, 20, "\u0301", 0), glyph(6.5, 20, "\u0301", 0), glyph(10, 23.5, "\u0301", 0)]
    }

    it "excludes the marks" do
      expect(result.map(&:text)).to eq(["a"])
    end
  end

  context "when a run without a width has text that isn't valid UTF-8" do
    let(:runs) { [glyph(10, 20, "a"), glyph(16, 20, [0xDC00].pack("U*"), 0)] }

    it "excludes the run" do
      expect(result.map(&:text)).to eq(["a"])
    end
  end
end
