# typed: false
# coding: utf-8

# A set of integration specs that assert we raise expected errors when trying to parse PDFs that
# are invalid. Usually they have some form of corruption that we're unable to compensate for

describe PDF::Reader, "integration specs with invalid PDF files" do

  context "Empty file" do
    it "raises an exception" do
      expect {
        PDF::Reader.new(StringIO.new(""))
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "PDF has a content stream refers to a non-existant font" do
    let(:filename) { pdf_spec_file("content_stream_refers_to_invalid_font") }

    it "raises an exception" do
      expect {
        reader = PDF::Reader.new(filename)
        reader.page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "Malformed PDF" do
    let(:filename) { pdf_spec_file("trailer_root_is_not_a_dict") }

    it "raises an exception if trailer Root is not a dict" do
      PDF::Reader.open(filename) do |reader|
        expect { reader.page(1) }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "PDF with missing page data" do
    let(:filename) { pdf_spec_file("invalid_pages") }

    it "raises a MalformedPDFError when an InvalidPageError is raised internally" do
      PDF::Reader.open(filename) do |reader|
        expect { reader.pages }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "PDF that has a content stream with a broken string" do
    let(:filename) { pdf_spec_file("broken_string") }

    # this file used to get us into a hard, endless loop. Make sure that doesn't still happen
    it "doesn't hang when extracting doc info" do
      Timeout::timeout(3) do
        expect {
          reader = PDF::Reader.new(filename)
          reader.info
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "gh-217" do
    let(:filename) { pdf_spec_file("gh-217") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-222" do
    let(:filename) { pdf_spec_file("gh-222") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  # The top level Pages object is corrupted and has no Count or Type key
  context "gh-223" do
    let(:filename) { pdf_spec_file("gh-223") }

    it "parses without error" do
      expect {
        parse_pdf(filename)
      }.to_not raise_error
    end

    it "has zero pages" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page_count).to eq 0
        expect(reader.pages).to eq []
      end
    end
  end

  context "gh-224" do
    let(:filename) { pdf_spec_file("gh-224") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-227" do
    let(:filename) { pdf_spec_file("gh-227") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-228" do
    let(:filename) { pdf_spec_file("gh-228") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-229" do
    let(:filename) { pdf_spec_file("gh-229") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-230" do
    let(:filename) { pdf_spec_file("gh-230") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-231" do
    let(:filename) { pdf_spec_file("gh-231") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-232" do
    let(:filename) { pdf_spec_file("gh-232") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-234" do
    let(:filename) { pdf_spec_file("gh-234") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-235" do
    let(:filename) { pdf_spec_file("gh-235") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-236" do
    let(:filename) { pdf_spec_file("gh-236") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-237" do
    let(:filename) { pdf_spec_file("gh-237") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-238" do
    let(:filename) { pdf_spec_file("gh-238") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-239" do
    let(:filename) { pdf_spec_file("gh-239") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-240" do
    let(:filename) { pdf_spec_file("gh-240") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-241" do
    let(:filename) { pdf_spec_file("gh-241") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "gh-242" do
    let(:filename) { pdf_spec_file("gh-242") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  # This one raised an unexpected exception in v2.0.0, but since v2.6.0 (and PR #372) it works
  # without error
  context "gh-243" do
    let(:filename) { pdf_spec_file("gh-243") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to_not raise_error
    end
  end

  # This one raised an unexpected exception in v2.0.0, but since v2.4.0 (and PR #309) it works
  # without error
  context "gh-244" do
    let(:filename) { pdf_spec_file("gh-244") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to_not raise_error
    end
  end

  # This encrypted PDF declares an invalid key length. It's not really that we don't support a
  # feature - we'll never support an invalid key length. We raise an unsupported fature error
  # anyway.
  context "gh-245" do
    let(:filename) { pdf_spec_file("gh-245") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::UnsupportedFeatureError)
    end
  end

  context "negative-xref-offset.pdf" do
    let(:filename) { pdf_spec_file("negative-xref-offset") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "content_stream_wrong_args.pdf" do
    let(:filename) { pdf_spec_file("content_stream_wrong_args") }

    it "raises MalformedPDFError when parsed" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "xref_offset_too_low.pdf" do
    let(:filename) { pdf_spec_file("xref_offset_too_low") }

    it "compensates for the error and can extract the paage text" do
      expect {
        parse_pdf(filename)
      }.to_not raise_error

      PDF::Reader.open(filename) do |pdf|
        expect(pdf.page(1).text).to eql(
          "The xref offset for the root object (obj 2) is a few bytes too low"
        )
      end
    end
  end

  context "stream_missing_endobj.pdf" do
    let(:filename) { pdf_spec_file("stream_missing_endobj") }

    it "compensates for the error and can extract the paage text" do
      expect {
        parse_pdf(filename)
      }.to_not raise_error

      PDF::Reader.open(filename) do |pdf|
        expect(pdf.page(1).text).to eql(
          "Object 4 (content stream) is missing the endobj token"
        )
      end
    end
  end

  context "loop-in-page-ancestors.pdf" do
    let(:filename) { pdf_spec_file("loop-in-page-ancestors") }

    it "detects the loop and raises an exception" do
      expect {
        parse_pdf(filename)
      }.to raise_error(PDF::Reader::MalformedPDFError, "loop found in ancestor path")
    end
  end

  # The following files are tiny but used to exhaust memory or loop effectively forever.
  # Each spec asserts they now finish quickly, either succeeding or raising an error.

  context "cid_widths_huge_range.pdf" do
    let(:filename) { pdf_spec_file("cid_widths_huge_range") }

    # a CID font with /W [0 2000000000 500] used to allocate one hash entry per CID
    it "extracts text without expanding the width range" do
      Timeout::timeout(3) do
        expect {
          PDF::Reader.new(filename).page(1).text
        }.not_to raise_error
      end
    end
  end

  context "flate_bomb_in_xref_stream.pdf" do
    let(:filename) { pdf_spec_file("flate_bomb_in_xref_stream") }

    # a 3.5KB xref stream, deflated twice, that inflates to ~2GB
    it "stops inflating at the stream size limit" do
      Timeout::timeout(10) do
        expect {
          PDF::Reader.new(filename)
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "object_stream_huge_n.pdf" do
    let(:filename) { pdf_spec_file("object_stream_huge_n") }

    # an empty object stream that claims /N 1000000000000
    it "stops reading object offsets at the end of the data" do
      Timeout::timeout(3) do
        expect {
          PDF::Reader.new(filename).page_count
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "tiff_predictor_zero_columns.pdf" do
    let(:filename) { pdf_spec_file("tiff_predictor_zero_columns") }

    # an xref stream with /DecodeParms << /Predictor 2 /Columns 0 >>
    it "rejects the zero row length" do
      Timeout::timeout(3) do
        expect {
          PDF::Reader.new(filename)
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "xref_stream_huge_size.pdf" do
    let(:filename) { pdf_spec_file("xref_stream_huge_size") }

    # an empty xref stream that claims /Size 1000000000000
    it "stops reading xref entries at the end of the data" do
      Timeout::timeout(3) do
        expect {
          PDF::Reader.new(filename).page_count
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "xref_table_huge_subsection.pdf" do
    let(:filename) { pdf_spec_file("xref_table_huge_subsection") }

    # a classic xref table with the subsection header "0 1000000000000" and no entries
    it "stops reading xref entries at the end of the data" do
      Timeout::timeout(3) do
        expect {
          PDF::Reader.new(filename)
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end

  context "xref_prev_self_loop.pdf" do
    let(:filename) { pdf_spec_file("xref_prev_self_loop") }

    # a classic xref table whose trailer has /Prev pointing at the same table
    it "loads the table once" do
      Timeout::timeout(3) do
        expect(PDF::Reader.new(filename).page_count).to eq(0)
      end
    end
  end

  context "xref_stream_prev_self_loop.pdf" do
    let(:filename) { pdf_spec_file("xref_stream_prev_self_loop") }

    # an xref stream whose /Prev points at the same stream
    it "loads the stream once" do
      Timeout::timeout(3) do
        expect(PDF::Reader.new(filename).page_count).to eq(0)
      end
    end
  end

  context "xref_prev_and_xrefstm_fanout.pdf" do
    let(:filename) { pdf_spec_file("xref_prev_and_xrefstm_fanout") }

    # 30 xref tables, where each trailer has /Prev and /XRefStm pointing at the next table
    it "opens without loading tables repeatedly" do
      Timeout::timeout(3) do
        expect(PDF::Reader.new(filename).page_count).to eq(0)
      end
    end
  end

  context "pages_tree_cycle.pdf" do
    let(:filename) { pdf_spec_file("pages_tree_cycle") }

    # a Pages node that is its own grandchild used to raise SystemStackError (#530)
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).pages
      }.to raise_error(PDF::Reader::MalformedPDFError, /cycle/)
    end
  end

  context "stream_length_self_reference.pdf" do
    let(:filename) { pdf_spec_file("stream_length_self_reference") }

    # a stream whose /Length references itself used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
    end
  end

  context "object_stream_self_reference.pdf" do
    let(:filename) { pdf_spec_file("object_stream_self_reference") }

    # an xref stream entry that places an object inside itself used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "object_stream_length_inside_itself.pdf" do
    let(:filename) { pdf_spec_file("object_stream_length_inside_itself") }

    # an object stream whose /Length lives inside itself used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  context "form_xobject_fan_out.pdf" do
    let(:filename) { pdf_spec_file("form_xobject_fan_out") }

    # each of 20 nested forms draws the next one twice, so the page draws about a million forms.
    # Text extraction used to run for minutes (GHSA-ch63-h7wf-rxf2)
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError, /more than 50000 form XObjects/)
    end
  end

  context "form_xobject_draws_itself.pdf" do
    let(:filename) { pdf_spec_file("form_xobject_draws_itself") }

    # a form that draws itself used to raise SystemStackError (GHSA-ch63-h7wf-rxf2)
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError, /nested more than 32 deep/)
    end
  end

  context "page_layout_tiny_text.pdf" do
    let(:filename) { pdf_spec_file("page_layout_tiny_text") }

    # 100 lines of 0.0001pt text used to shrink the layout grid so much that this page
    # rendered to about 800 million characters (#314)
    it "extracts all the text without a huge layout grid" do
      text = PDF::Reader.new(filename).page(1).text
      expect(text).to include("Tiny text and the PageLayout grid")
      expect(text).to include("Tiny line 001 of 100: this sentence is set at 0.0001 points")
      expect(text).to include("Tiny line 100 of 100: this sentence is set at 0.0001 points")
      expect(text.size).to be < 1_000_000
    end
  end

  context "nested_arrays_too_deep.pdf" do
    let(:filename) { pdf_spec_file("nested_arrays_too_deep") }

    # arrays nested 2,500 deep used to raise SystemStackError (GHSA-9g9p-xjf7-3f3r)
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).info
      }.to raise_error(PDF::Reader::MalformedPDFError, /nested more than 100 deep/)
    end

    it "still extracts the page text" do
      expect(PDF::Reader.new(filename).page(1).text).to include("nested 2,500 deep")
    end
  end

  context "deref_chain_too_deep.pdf" do
    let(:filename) { pdf_spec_file("deref_chain_too_deep") }

    # following a font's long chain of references used to raise SystemStackError
    # (GHSA-9g9p-xjf7-3f3r)
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError, /nested more than 256 deep/)
    end
  end

  context "name_tree_too_deep.pdf" do
    let(:filename) { pdf_spec_file("name_tree_too_deep") }

    # a name tree nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).named_destinations
      }.to raise_error(PDF::Reader::MalformedPDFError, /name tree nested more than 256 deep/)
    end

    it "still extracts the page text" do
      expect(PDF::Reader.new(filename).page(1).text).to include("10,000")
    end
  end

  context "number_tree_too_deep.pdf" do
    let(:filename) { pdf_spec_file("number_tree_too_deep") }

    # a page labels number tree nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).label
      }.to raise_error(PDF::Reader::MalformedPDFError, /number tree nested more than 256 deep/)
    end

    it "still extracts the page text" do
      expect(PDF::Reader.new(filename).page(1).text).to include("10,000")
    end
  end

  context "form_fields_too_deep.pdf" do
    let(:filename) { pdf_spec_file("form_fields_too_deep") }

    # form fields nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).form_fields
      }.to raise_error(PDF::Reader::MalformedPDFError, /form fields nested more than 256 deep/)
    end

    it "still extracts the page text" do
      expect(PDF::Reader.new(filename).page(1).text).to include("10,000")
    end
  end

  context "outline_too_deep.pdf" do
    let(:filename) { pdf_spec_file("outline_too_deep") }

    # an outline nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).outlines
      }.to raise_error(PDF::Reader::MalformedPDFError, /outline nested more than 256 deep/)
    end

    it "still extracts the page text" do
      expect(PDF::Reader.new(filename).page(1).text).to include("10,000")
    end
  end

  context "page_tree_too_deep.pdf" do
    let(:filename) { pdf_spec_file("page_tree_too_deep") }

    # a page tree nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).pages
      }.to raise_error(PDF::Reader::MalformedPDFError, /page tree nested more than 256 deep/)
    end
  end

  context "page_parent_chain_too_deep.pdf" do
    let(:filename) { pdf_spec_file("page_parent_chain_too_deep") }

    # a chain of page Parents nested 10,000 levels deep used to raise SystemStackError
    it "raises MalformedPDFError" do
      expect {
        PDF::Reader.new(filename).page(1).text
      }.to raise_error(PDF::Reader::MalformedPDFError, /page tree nested more than 256 deep/)
    end
  end

  context "actual_text_long_span.pdf" do
    let(:filename) { pdf_spec_file("actual_text_long_span") }

    # 20,000 characters of ActualText over 20,000 glyphs used to convert the whole text to UTF-8
    # for every glyph, which took minutes (GHSA-j3vj-6cw8-73vq)
    it "extracts the ActualText quickly" do
      Timeout::timeout(3) do
        text = PDF::Reader.new(filename).page(1).text
        expect(text).to include("This page has two marked-content spans of 20,000 glyphs.")
        expect(text).to include("a" * 20_000)
      end
    end
  end

  # a very basic sanity check that we can open this file and extract interesting data
  def parse_pdf(filename)
    PDF::Reader.open(filename) do |reader|
      reader.pdf_version
      reader.info
      reader.metadata
      reader.objects
      reader.page_count

      reader.pages.each do |page|
        page.fonts.to_s
        page.text.to_s
        page.raw_content.to_s
      end
    end
  end
end
