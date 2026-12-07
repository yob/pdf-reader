# typed: false
# coding: utf-8

describe PDF::Reader::PageLayout do
  describe "#to_s" do
    context "with an A4 page" do
      let(:mediabox) { PDF::Reader::Rectangle.new(0, 0, 595.28, 841.89)}

      context "with no words" do
        subject { PDF::Reader::PageLayout.new([], mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("")
        end
      end

      context "with only blank word(s)" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "")
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("")
        end
      end

      context "with one word" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello")
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello")
        end
      end
      context "with one run directly below another" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(30, 687, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello\nWorld")
        end
      end
      context "with one two words on one line, separated by a font size gap" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(92, 700, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello World")
        end
      end

      context "with two words on one line, separated just over the mean glyph width" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(91, 700, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello World")
        end
      end

      context "with one two words on one line, separated just over 2x the mean glyph width" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(101, 700, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello  World")
        end
      end

      context "with one run directly below another and indented by just over 1 font size gap" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(43, 687, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello\n World")
        end
      end

      context "with one run directly below another and the first indented by just over 1x fs gap" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(43, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(30, 687, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq(" Hello\nWorld")
        end
      end

      context "with one run directly below another with 1 font size gap" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(30, 676, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello\n\nWorld")
        end
      end

      context "with one run that has an implausible font size of 0" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 0, "Hello"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello")
        end
      end

      context "with one run that has a negative width" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, -50, 12, "Hello"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello")
        end
      end

      context "with one run that's positioned at 0,0" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(0, 0, 50, 18, "Hello World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "returns a correct string" do
          expect(subject.to_s).to eq("Hello World")
        end
      end

      context "with two lines whose baselines round to the same grid row" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(30, 695, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps both lines instead of overwriting the first" do
          expect(subject.to_s).to eq("Hello\nWorld")
        end
      end

      context "with two runs on one baseline that overlap on the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello"),
            PDF::Reader::TextRun.new(35, 700, 50, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps both runs instead of overwriting the first" do
          expect(subject.to_s).to eq("HelloWorld")
        end
      end

      context "with two runs on one baseline that are apart on the page but overlap on the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 10, 12, "Hello"),
            PDF::Reader::TextRun.new(46, 700, 40, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps a space between them" do
          expect(subject.to_s).to eq("Hello World")
        end
      end

      context "with runs pushed past the right edge of the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(0, 750, 12, 12, "Hi"),
            PDF::Reader::TextRun.new(575, 700, 10, 12, "Hello"),
            PDF::Reader::TextRun.new(590, 700, 30, 12, "World"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "extends the row to fit them" do
          expect(subject.to_s.lines.last.strip).to eq("Hello World")
        end
      end

      context "with two columns where a line in the first is too long for the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(40, 700, 120, 12, "a" * 20),
            PDF::Reader::TextRun.new(40, 686, 120, 12, "b" * 40),
            PDF::Reader::TextRun.new(40, 672, 120, 12, "c" * 20),
            PDF::Reader::TextRun.new(200, 698, 120, 12, "right one"),
            PDF::Reader::TextRun.new(200, 684, 120, 12, "right two"),
            PDF::Reader::TextRun.new(200, 670, 120, 12, "right three"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "starts every line of the second column in the same place" do
          lines = subject.to_s.lines
          expect(lines.size).to eq(3)
          expect(lines.map { |line| line.index("right") }.uniq.size).to eq(1)
        end
      end

      context "with one word and the mediabox is provided as a 4-element array" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 50, 12, "Hello")
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox.to_a)}

        it "returns a correct string and prints a deprecation warning" do
          expect(subject.to_s).to eq("Hello")
        end
      end
    end
    context "with a page that's too small to fit any of the text" do
      let(:mediabox) { PDF::Reader::Rectangle.new(0, 0, 46.560, 32.640)}
      let(:font_size) { 72 }

      it "returns an empty string" do
        run = PDF::Reader::TextRun.new(0, 0, 50, font_size, "a")
        layout = PDF::Reader::PageLayout.new([run], mediabox)
        expect(layout.to_s).to eq("")
      end
    end

  end
end
