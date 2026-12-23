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

        it "returns the same string whatever order the runs are in" do
          expected = subject.to_s
          expect(PDF::Reader::PageLayout.new(runs.reverse, mediabox).to_s).to eq(expected)
          expect(
            PDF::Reader::PageLayout.new(runs.shuffle(random: Random.new(1)), mediabox).to_s
          ).to eq(expected)
        end
      end

      context "with two columns whose baselines don't line up" do
        # each column's baselines are 3.5pt apart, too far to count as the same
        # line, but close enough that both columns round to the same rows
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(40, 697.6, 48, 12, "left one"),
            PDF::Reader::TextRun.new(40, 685.5, 120, 12, "b" * 40),
            PDF::Reader::TextRun.new(40, 673.5, 60, 12, "left three"),
            PDF::Reader::TextRun.new(200, 694.1, 54, 12, "right one"),
            PDF::Reader::TextRun.new(200, 682.0, 54, 12, "right two"),
            PDF::Reader::TextRun.new(200, 670.0, 66, 12, "right three"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps the columns side by side without adding rows" do
          lines = subject.to_s.lines.map(&:rstrip)
          expect(lines.size).to eq(3)
          expect(lines.map { |line| line.index("right") }.uniq.size).to eq(1)
        end
      end

      context "with an indented line in a column that's pushed right" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(40, 700, 48, 12, "left one"),
            PDF::Reader::TextRun.new(40, 686, 120, 12, "b" * 40),
            PDF::Reader::TextRun.new(40, 672, 60, 12, "left three"),
            PDF::Reader::TextRun.new(200, 698, 54, 12, "right one"),
            PDF::Reader::TextRun.new(212, 684, 48, 12, "indented"),
            PDF::Reader::TextRun.new(200, 670, 66, 12, "right three"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps the indent" do
          lines = subject.to_s.lines
          expect(lines[1].index("indented")).to eq(lines[0].index("right one") + 2)
        end
      end

      context "with a title above two columns" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(40, 720, 186, 12, "A title that spans both columns"),
            PDF::Reader::TextRun.new(40, 700, 48, 12, "left one"),
            PDF::Reader::TextRun.new(40, 686, 120, 12, "b" * 40),
            PDF::Reader::TextRun.new(40, 672, 60, 12, "left three"),
            PDF::Reader::TextRun.new(200, 698, 54, 12, "right one"),
            PDF::Reader::TextRun.new(200, 684, 54, 12, "right two"),
            PDF::Reader::TextRun.new(200, 670, 66, 12, "right three"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "still finds the columns below the title" do
          lines = subject.to_s.lines.map(&:rstrip).reject(&:empty?)
          expect(lines.first).to eq("A title that spans both columns")
          expect(lines.drop(1).map { |line| line.index("right") }.uniq.size).to eq(1)
        end
      end

      context "with a table row whose cells have slightly different baselines" do
        # the label column is 8pt text with lines closer together than a grid
        # row (which the 12pt body text below sets), so "Revision Date"
        # collides with "Issue Date" and has to move down. "PDF. For full" is
        # on the same table row and should move with it
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(40, 628.41, 36, 8, "Owner: Ab"),
            PDF::Reader::TextRun.new(40, 618.81, 40, 8, "Issue Date"),
            PDF::Reader::TextRun.new(40, 609.21, 52, 8, "Revision Date"),
            PDF::Reader::TextRun.new(40, 599.61, 32, 8, "Approved"),
            PDF::Reader::TextRun.new(200, 625.08, 84, 12, "Some body text"),
            PDF::Reader::TextRun.new(200, 610.68, 78, 12, "PDF. For full"),
            PDF::Reader::TextRun.new(200, 596.28, 78, 12, "Exporting PDF"),
          ] + 8.times.map { |i|
            PDF::Reader::TextRun.new(40, 500 - i * 14, 84, 12, "Body text #{i}")
          }
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "keeps the cells on the same line" do
          line = subject.to_s.lines.find { |l| l.include?("Revision Date") }
          expect(line).to include("PDF. For full")
        end
      end

      context "with three lines whose baselines round to the same grid row" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 6, 12, "a"),
            PDF::Reader::TextRun.new(30, 696, 6, 12, "b"),
            PDF::Reader::TextRun.new(30, 692, 6, 12, "c"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "puts them on consecutive lines, top to bottom" do
          expect(subject.to_s).to eq("a\nb\nc")
        end
      end

      context "with a word split into two runs that touch but overlap on the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 10, 12, "Hel"),
            PDF::Reader::TextRun.new(40, 700, 30, 12, "lo"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "joins them without a space" do
          expect(subject.to_s).to eq("Hello")
        end
      end

      context "with a word split into two runs that touch but are apart on the grid" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 45, 12, "Hel"),
            PDF::Reader::TextRun.new(75, 700, 10, 12, "lo"),
            PDF::Reader::TextRun.new(30, 680, 15, 12, "abc"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "joins them without a space" do
          expect(subject.to_s.lines.first.strip).to eq("Hello")
        end
      end

      context "with a superscript after a word and a footnote marker before one" do
        let!(:runs) do
          [
            PDF::Reader::TextRun.new(30, 700, 30, 12, "mc"),
            PDF::Reader::TextRun.new(60, 705, 4, 8, "2"),
            PDF::Reader::TextRun.new(76, 705, 4, 8, "3"),
            PDF::Reader::TextRun.new(80, 700, 24, 12, "Note"),
          ]
        end
        subject { PDF::Reader::PageLayout.new(runs, mediabox)}

        it "places them on the line of the text they touch, in their Unicode forms" do
          expect(subject.to_s.squeeze(" ")).to eq("mc² ³Note")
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
