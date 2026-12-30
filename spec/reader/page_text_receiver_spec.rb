# typed: false
# coding: utf-8

describe PDF::Reader::PageTextReceiver do

  it "returns the text content from cairo-basic.pdf page 1" do
    @reader   = PDF::Reader.new(pdf_spec_file("cairo-basic"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to eql("Hello James")
  end

  it "returns the text content from cairo-multiline.pdf page 1" do
    @reader   = PDF::Reader.new(pdf_spec_file("cairo-multiline"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to match(/\AHello World$.+^From James\Z/m)
  end

  it "returns the text content from Form XObjects" do
    @reader   = PDF::Reader.new(pdf_spec_file("form_xobject"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to eql("James Healy")
  end

  it "returns merged text content from the regular page and a Form XObjects" do
    @reader   = PDF::Reader.new(pdf_spec_file("form_xobject_more"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to match(/\AJames Healy$.+^Some regular content\Z/m)
  end

  it "parses a page with nested Form XObjects" do
    @reader   = PDF::Reader.new(pdf_spec_file("nested_form_xobject"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to eql("")
  end

  it "parses a page with nested Form XObjects" do
    @reader   = PDF::Reader.new(pdf_spec_file("nested_form_xobject_another"))
    @page     = @reader.page(1)
    @receiver = PDF::Reader::PageTextReceiver.new

    @page.walk(@receiver)

    expect(@receiver.content).to match(/\Aone$.+^two$.+^three$.+^four\Z/m)
  end

  context "with word spacing" do
    let(:fonts) do
      {
        F1: { Subtype: :Type1, BaseFont: :Helvetica, Encoding: :WinAnsiEncoding },
        F2: {
          Subtype: :Type0, BaseFont: :Arial, Encoding: :"Identity-H",
          DescendantFonts: [{ Subtype: :CIDFontType2, BaseFont: :Arial, DW: 500 }],
          ToUnicode: PDF::Reader::Stream.new(
            {}, "1 beginbfrange <0020> <005A> <0020> endbfrange"
          )
        }
      }
    end
    let(:page) do
      double(
        cache: {}, objects: PDF::Reader::ObjectHash.allocate, fonts: fonts,
        xobjects: {}, color_spaces: {}, rectangles: {}, rotate: 0
      )
    end
    let(:receiver) { PDF::Reader::PageTextReceiver.new.tap { |receiver| receiver.page = page } }
    let(:last_run) { receiver.runs(rect: nil, merge: false).last }

    before do
      receiver.begin_text_object
      receiver.set_word_spacing(100)
    end

    it "adds the spacing to spaces in a simple font" do
      receiver.set_text_font_and_size(:F1, 10)
      receiver.show_text("A B")

      expect(last_run.text).to eql("B")
      expect(last_run.x).to be_within(0.01).of(6.67 + 2.78 + 100)
    end

    it "adds the spacing to spaces that ActualText replaces" do
      receiver.set_text_font_and_size(:F1, 10)
      receiver.begin_marked_content_with_pl(:Span, { ActualText: "X Y" })
      receiver.show_text("A B")
      receiver.end_marked_content
      receiver.show_text("C")

      expect(last_run.text).to eql("C")
      expect(last_run.x).to be_within(0.01).of(6.67 + 2.78 + 6.67 + 100)
    end

    it "does not add the spacing to two-byte codes in a composite font" do
      receiver.set_text_font_and_size(:F2, 10)
      receiver.show_text("\x00A\x00 \x00B".b)

      expect(last_run.text).to eql("B")
      expect(last_run.x).to be_within(0.01).of(10)
    end
  end

  context "with ActualText that replaces several glyphs" do
    let(:page) do
      double(
        cache: {}, objects: PDF::Reader::ObjectHash.allocate,
        fonts: { F1: { Subtype: :Type1, BaseFont: :Helvetica, Encoding: :WinAnsiEncoding } },
        xobjects: {}, color_spaces: {}, rectangles: {}, rotate: 0
      )
    end
    let(:receiver) { PDF::Reader::PageTextReceiver.new.tap { |receiver| receiver.page = page } }
    let(:runs) { receiver.runs(rect: nil, merge: false) }

    before do
      receiver.begin_text_object
      receiver.set_text_font_and_size(:F1, 10)
    end

    it "makes the run as wide as all of the glyphs" do
      receiver.begin_marked_content_with_pl(:Span, { ActualText: "X" })
      receiver.show_text("ABC")
      receiver.end_marked_content

      expect(runs.map(&:text)).to eql(["X"])
      expect(runs.first.width).to be_within(0.01).of(6.67 + 6.67 + 7.22)
    end

    it "doesn't include glyphs on another line in the width" do
      receiver.begin_marked_content_with_pl(:Span, { ActualText: "X" })
      receiver.show_text("AB")
      receiver.move_text_position(100, -20)
      receiver.show_text("C")
      receiver.end_marked_content

      expect(runs.map(&:text)).to eql(["X"])
      expect(runs.first.width).to be_within(0.01).of(6.67 + 6.67)
    end

    it "leaves a gap when a tab replaces a row of dots" do
      receiver.begin_marked_content_with_pl(:Span, { ActualText: "\t" })
      receiver.show_text("....")
      receiver.end_marked_content

      expect(runs.map(&:text)).to eql(["\t"])
      expect(runs.first.width).to be_within(0.01).of(2.78)
    end

    it "uses the glyphs when ActualText isn't a string" do
      receiver.begin_marked_content_with_pl(:Span, { ActualText: 42 })
      receiver.show_text("AB")
      receiver.end_marked_content

      expect(runs.map(&:text)).to eql(["A", "B"])
    end
  end

end
