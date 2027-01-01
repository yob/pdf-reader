# typed: false
# coding: utf-8

# These specs are a kind of integration spec. They're not unit testing small pieces
# of code, it's just parsing a range of PDF files and ensuring the result is
# consistent. An extra check to make sure parsing these files will continue
# to work for our users.
#
# Where possible, specs that unit test correctly should be written in addition to
# these

describe PDF::Reader, "integration specs" do

  context "cairo-unicode-short" do
    let(:filename) { pdf_spec_file("cairo-unicode-short") }

    it "extracts unicode strings correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eql("Chunky Bacon")
      end
    end

    it "extracts unicode strings correctly from part of the page" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(
          page.text(rect: PDF::Reader::Rectangle.new(29, 779, 100, 800))
        ).to eql("Chunky")
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # pitstop co-ords
    # C 32.0176, 779.5879
    # h 48.8279, 779.89
    # u 60.2067, 779.5879
    # n 73.8355, 779.89
    # k 87.3393, 779.89
    # y 97.3745, 775.4526
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(29, 779, 100, 800)
        )
        expect(some_runs.size).to eql(6)
        expect(some_runs[0].text).to eql("C")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(30,779.89))
        expect(some_runs[1].text).to eql("h")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(44.89,779.89))
        expect(some_runs[2].text).to eql("u")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(58.39, 779.89))
        expect(some_runs[3].text).to eql("n")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(71.89, 779.89))
        expect(some_runs[4].text).to eql("k")
        expect(some_runs[4].origin).to be_close_to(PDF::Reader::Point.new(85.40, 779.89))
        expect(some_runs[5].text).to eql("y")
        expect(some_runs[5].origin).to be_close_to(PDF::Reader::Point.new(96.73, 779.89))
      end
    end

    it "is portrait orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("portrait")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 portrait
        expect(page.width).to be_within(0.1).of(595.28)
        expect(page.height).to be_within(0.1).of(841.89)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin).to eq PDF::Reader::Point.new(0,0)
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.encrypted?).to eql(false)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end
  end

  context "vertical-text-in-identity-v" do
    let(:filename) { pdf_spec_file("vertical-text-in-identity-v") }

    it "interprets Identity-V encoded strings correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text.split.map(&:strip)).to eql(%w{V e r t i c a l T e x t})
      end
    end
  end

  context "adobe_sample" do
    let(:filename) { pdf_spec_file("adobe_sample") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("This is a sample PDF file")
        expect(page.text).to include("If you can read this, you already have Adobe Acrobat")
      end
    end
  end

  context "dutch PDF with NBSP characters" do
    let(:filename) { pdf_spec_file("dutch") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.pages.size).to eql(3)

        page = reader.page(1)
        expect(page.text).to include(
          "Dit\302\240is\302\240een\302\240pdf\302\240test\302\240van\302\240drie\302\240pagina"
        )
        expect(page.text).to include("’s")
        expect(page.text).to include("Pagina\302\2401")
      end
    end
  end

  context "PDF with a difference table" do
    let(:filename) { pdf_spec_file("difference_table") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eql("Goiás")
      end
    end
  end

  context "PDF with a difference table (v2)" do
    let(:filename) { pdf_spec_file("difference_table2") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eql("This PDF contains ligatures,for example in “ﬁle”and “ﬂoor”.")
      end
    end
  end

  context "PDF with spaces between the stream keyword and its EOL" do
    let(:filename) { pdf_spec_file("content_stream_spaces_before_eol") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to start_with("This PDF has a content stream with spaces")
        expect(page.text).to end_with("Some PDF writers do this.")
      end
    end
  end

  context "PDF with a content stream that has trailing whitespace" do
    let(:filename) { pdf_spec_file("content_stream_trailing_whitespace") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to match(/Tax\s+Invoice/)
      end
    end
  end

  context "PDF with a content stream that is enclosed with CR characters only" do
    let(:filename) { pdf_spec_file("content_stream_cr_only") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("This is a weird PDF file")
      end
    end
  end

  context "PDF with a content stream that is missing an operator (has hanging params)" do
    let(:filename) { pdf_spec_file("content_stream_missing_final_operator") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to match(/Locatrix/)
        expect(reader.page(2).text).to match(/Ubuntu/)
      end
    end
  end

  # this spec is to detect an hard lock issue some people were encountering on some OSX
  # systems. Real pain to debug.
  context "PDF with a string containing a high byte (D1) under MacRomanEncoding" do
    let(:filename) { pdf_spec_file("hard_lock_under_osx") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text[0,1]).to eql("’")
      end
    end
  end

  context "PDF with a stream that has its length specified as an indirect reference" do
    let(:filename) { pdf_spec_file("content_stream_with_length_as_ref") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("Hello World")
      end
    end
  end

  # PDF::Reader::XRef#object was saving an incorrect position when seeking. We
  # were saving the current pos of the underlying IO stream, then seeking back
  # to it. This was fine, except when there was still content in the buffer.
  context "PDF with a stream length specified via indirect object and uses windows line breaks" do
    let(:filename) { pdf_spec_file("content_stream_with_length_as_ref_and_windows_breaks") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("Hello World")
      end
    end
  end

  context "PDF with prose exported from Open Office" do
    let(:filename) { pdf_spec_file("openoffice-2.2") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("Writing Briefly")
      end
    end

    it "extracts paragraphs correctly" do
      PDF::Reader.open(filename) do |reader|
        paras = reader.page(1).paragraphs
        expect(paras.size).to eql(5)
        expect(paras[0]).to eql("Writing Briefly")
        expect(paras[4]).to include("As for how to write well")
      end
    end
  end

  context "PDF that uses an ASCII85Decode filter" do
    let(:filename) { pdf_spec_file("ascii85_filter") }

    # The text on this page is rotated 45 degrees, so mapping it to plain text isn't straight
    # forward. Still, it'd be nice to see if this can be improved somehow
    #
    # If not, maybe it'd be good to drop this spec, and replace it with one that confirms the text
    # position if a few key characters
    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.split("\n")
        expect(lines[0].strip).to eq("EtI")
        expect(lines[1].strip).to eq("su  unia")
      end
    end
  end

  context "PDF that has an inline image in a content stream with no line breaks" do
    let(:filename) { pdf_spec_file("inline_image_single_line_content_stream") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.strip[0,7]).to eql("WORKING")
      end
    end
  end

  context "PDF that has dummy inline data no white-space before EI" do
    let(:filename) { pdf_spec_file("inline_data_followed_by_ei") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("ID followed by EI on same line\n__END__")
      end
    end
  end

  context "PDF that uses Form XObjects to repeat content" do
    let(:filename) { pdf_spec_file("form_xobject") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("James Healy")
        expect(reader.page(2).text).to eql("James Healy")
      end
    end
  end

  context "PDF that uses Form XObjects to repeat content" do
    let(:filename) { pdf_spec_file("form_xobject_more") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("Some regular content")
        expect(reader.page(1).text).to include("James Healy")
        expect(reader.page(2).text).to include("€10")
        expect(reader.page(2).text).to include("James Healy")
      end
    end
  end

  context "PDF that uses indirect Form XObjects to repeat content" do
    let(:filename) { pdf_spec_file("indirect_xobject") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).not_to be_nil
      end
    end
  end

  context "PDF that has a Form XObjects that references itself" do
    let(:filename) { pdf_spec_file("form_xobject_recursive") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("this form XObject contains a reference to itself")
      end
    end
  end

  context "PDF that uses multiple content streams for a single page" do
    let(:filename) { pdf_spec_file("split_params_and_operator") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("My name is")
        expect(reader.page(1).text).to include("James Healy")
      end
    end
  end

  context "PDF that has a single space after the EOF marker" do
    let(:filename) { pdf_spec_file("space_after_eof") }

    # This text is rotated at 45 degrees, which isn't particularly easy to map to plain text
    # It would be nice if all the "Hello World" characters were at least visible though
    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("     rld\n   W o\n  lo\nHel")
      end
    end
  end

  context "PDF that was generated in open office 3" do
    let(:filename) { pdf_spec_file("oo3") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("test")
      end
    end
  end

  context "PDF has newlines at the start of a content stream" do
    let(:filename) { pdf_spec_file("content_stream_begins_with_newline") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("This file has a content stream that begins with \\n\\n")
      end
    end
  end

  context "PDF has password mutiple of 32" do
    let(:filename) { pdf_spec_file("encrypted_pdf_with_64_chars_string") }
    let(:pass) { "8c24e855ef6f2eeabe9beb87478cef5ba14aa6e627364f3c7e2b1101bb791729" }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("Dummy PDF file")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => true,
            :copy? => false, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => false, :assemble? => true
          )
        end
      end
    end
  end

  context "encrypted_version1_revision2_40bit_rc4_user_pass_apples" do
    let(:filename) { pdf_spec_file("encrypted_version1_revision2_40bit_rc4_user_pass_apples") }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115142929+11'00'"
          )
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115142929+11'00'"
          )
        end
      end
    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => false, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => false, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version1_revision2_40bit_rc4_user_pass_accented" do
    let(:filename) { pdf_spec_file("encrypted_version1_revision2_40bit_rc4_user_pass_accented") }
    let(:text) {
      "This sample file is encrypted with a user password.\n" \
      "User password: pässwörd\n" \
      "Owner password: öwnér"
    }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "pässwörd") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "öwnér") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the wrong pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename, :password => "wrönğ") do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end
  end

  context "encrypted_version1_revision2_128bit_rc4_blank_user_password" do
    let(:filename) { pdf_spec_file("encrypted_version1_revision2_128bit_rc4_blank_user_password") }

    context "with no user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).text).to eql("WOOOOO DOCUMENT!")
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text"
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end

    context "encrypted PDF with a comment" do
      it "decrypts the comment's text" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).annotations.map { |annot| [annot.subtype, annot.contents] }).to eq([
            [:Text, "This document was created with Prince, a great way of getting web content " \
                    "onto paper."],
            [:Popup, nil],
          ])
        end
      end
    end
  end

  context "encrypted_version2_revision3_128bit_rc4_blank_user_pass" do
    let(:filename) { pdf_spec_file("encrypted_version2_revision3_128bit_rc4_blank_user_pass") }

    context "with no user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).text).to eql("This sample file is encrypted with no user password")
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text"
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end

    context "encrypted PDF with a language and no MarkInfo" do
      it "isn't tagged and reports its decrypted language" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.tagged?).to eq(false)
          expect(reader.language).to eq("en-AU")
        end
      end
    end
  end

  context "encrypted_version1_revision2_128bit_rc4_no_doc_id" do
    let(:filename) {pdf_spec_file("encrypted_version1_revision2_128bit_rc4_no_doc_id") }

    context "with no user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).text).to eql(
            "This encryped file breaks compatability with the PDF spec " \
            "because it has no document ID"
          )
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text"
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end
  end

  context "encrypted_version2_revision3_128bit_rc4_user_pass_apples" do
    let(:filename) { pdf_spec_file("encrypted_version2_revision3_128bit_rc4_user_pass_apples") }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'"
          )
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'"
          )
        end
      end
    end

    context "with no pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename) do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version2_revision3_128bit_rc4_user_pass_accented" do
    let(:filename) { pdf_spec_file("encrypted_version2_revision3_128bit_rc4_user_pass_accented") }
    let(:text) {
      "This sample file is encrypted with a user password.\n" \
      "User password: pässwörd\n" \
      "Owner password: öwnér"
    }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "pässwörd") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "öwnér") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the wrong pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename, :password => "wrönğ") do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end
  end

  context "encrypted_version4_revision_4user_pass_apples_enc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version4_revision4_128bit_rc4_user_pass_apples_enc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170114125054+11'00'"
          )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end
    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170114125054+11'00'"
          )
        end
      end
    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => true, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version4_revision4_128bit_rc4_user_pass_apples_unenc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version4_revision4_128bit_rc4_user_pass_apples_unenc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate => "D:20170114125141+11'00'"
          )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end
    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate => "D:20170114125141+11'00'"
          )
        end
      end
    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => true, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version4_revision4_128bit_aes_user_pass_apples_enc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version4_revision4_128bit_aes_user_pass_apples_enc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :CreationDate=>"D:20110814231057+10'00'",
            :Creator=>"Writer",
            :ModDate=>"D:20170115224117+11'00'",
            :Producer=>"LibreOffice 3.3",
          )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :CreationDate=>"D:20110814231057+10'00'",
            :Creator=>"Writer",
            :ModDate=>"D:20170115224117+11'00'",
            :Producer=>"LibreOffice 3.3",
          )
        end
      end

    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => false, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version4_revision4_128bit_aes_user_pass_apples_unenc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version4_revision4_128bit_aes_user_pass_apples_unenc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :CreationDate=>"D:20110814231057+10'00'",
            :Creator=>"Writer",
            :ModDate=>"D:20170115224244+11'00'",
            :Producer=>"LibreOffice 3.3",
          )
        end
      end


      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :CreationDate=>"D:20110814231057+10'00'",
            :Creator=>"Writer",
            :ModDate=>"D:20170115224244+11'00'",
            :Producer=>"LibreOffice 3.3",
          )
        end
      end

    end

    context "with passes that end in a character PDFDocEncoding doesn't have" do
      it "opens the file with the user pass" do
        PDF::Reader.open(filename, :password => "applesя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "opens the file with the owner pass" do
        PDF::Reader.open(filename, :password => "passwordя") do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => false, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version4_revision4_128bit_aes_user_pass_accented" do
    let(:filename) { pdf_spec_file("encrypted_version4_revision4_128bit_aes_user_pass_accented") }
    let(:text) {
      "This sample file is encrypted with a user password.\n" \
      "User password: pässwörd\n" \
      "Owner password: öwnér"
    }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "pässwörd") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "öwnér") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the wrong pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename, :password => "wrönğ") do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end
  end

  context "encrypted_version5_revision5_256bit_aes_user_pass_apples_enc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version5_revision5_256bit_aes_user_pass_apples_enc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
                                     :Author => "Gyuchang Jun",
                                     :CreationDate => "D:20170312093033+00'00'",
                                     :Creator => "Microsoft Word",
                                     :ModDate => "D:20170312093033+00'00'"
                                 )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
                                     :Author => "Gyuchang Jun",
                                     :CreationDate => "D:20170312093033+00'00'",
                                     :Creator => "Microsoft Word",
                                     :ModDate => "D:20170312093033+00'00'"
                                 )
        end
      end

    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end
  end

  context "encrypted_version5_revision5_256bit_aes_user_pass_apples_unenc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version5_revision5_256bit_aes_user_pass_apples_unenc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
                                     :Author => "Gyuchang Jun",
                                     :CreationDate => "D:20170312093033+00'00'",
                                     :Creator => "Microsoft Word",
                                     :ModDate => "D:20170312093033+00'00'"
                                 )
        end
      end


      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to include("This sample file is encrypted")
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
                                     :Author => "Gyuchang Jun",
                                     :CreationDate => "D:20170312093033+00'00'",
                                     :Creator => "Microsoft Word",
                                     :ModDate => "D:20170312093033+00'00'"
                                 )
        end
      end

    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end
  end

  context "encrypted_version5_revision5_256bit_aes_user_pass_accented" do
    let(:filename) { pdf_spec_file("encrypted_version5_revision5_256bit_aes_user_pass_accented") }
    let(:text) {
      "This sample file is encrypted with a user password.\n" \
      "User password: pässwörd\n" \
      "Owner password: öwnér"
    }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "pässwörd") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "öwnér") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the wrong pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename, :password => "wrönğ") do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end
  end

  context "encrypted_version5_revision6_256bit_aes_user_pass_apples_enc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version5_revision6_256bit_aes_user_pass_apples_enc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to start_with(
            "This sample file is encrypted with a user password"
          )
        end
      end
      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115224358+11'00'"
          )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to start_with(
            "This sample file is encrypted with a user password"
          )
        end
      end
      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115224358+11'00'"
          )
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => false, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version5_revision6_256bit_aes_user_pass_apples_unenc_metadata" do
    let(:filename) {
      pdf_spec_file("encrypted_version5_revision6_256bit_aes_user_pass_apples_unenc_metadata")
    }

    context "with the user pass" do
      let(:pass) { "apples" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to start_with(
            "This sample file is encrypted with a user password"
          )
        end
      end

      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115224526+11'00'"
          )
        end
      end

      it "correctly extracts metadata" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.metadata).to include("<x:xmpmeta")
        end
      end
    end

    context "with the owner pass" do
      let(:pass) { "password" }

      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.page(1).text).to start_with(
            "This sample file is encrypted with a user password"
          )
        end
      end
      it "correctly extracts info" do
        PDF::Reader.open(filename, :password => pass) do |reader|
          expect(reader.info).to eq(
            :Creator=>"Writer",
            :Producer=>"LibreOffice 3.3",
            :CreationDate=>"D:20110814231057+10'00'",
            :ModDate=>"D:20170115224526+11'00'"
          )
        end
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename, :password => "apples") do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => false, :print_high_quality? => false, :modify? => false,
            :copy? => false, :annotate? => false, :fill_forms? => false,
            :extract_for_accessibility? => true, :assemble? => false
          )
        end
      end
    end
  end

  context "encrypted_version5_revision6_256bit_aes_user_pass_accented" do
    let(:filename) { pdf_spec_file("encrypted_version5_revision6_256bit_aes_user_pass_accented") }
    let(:text) {
      "This sample file is encrypted with a user password.\n" \
      "User password: pässwörd\n" \
      "Owner password: öwnér"
    }

    context "with the user pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "pässwörd") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the owner pass" do
      it "correctly extracts text" do
        PDF::Reader.open(filename, :password => "öwnér") do |reader|
          expect(reader.page(1).text).to eql(text)
        end
      end
    end

    context "with the wrong pass" do
      it "raises an exception" do
        expect {
          PDF::Reader.open(filename, :password => "wrönğ") do |reader|
            reader.page(1).text
          end
        }.to raise_error(PDF::Reader::EncryptedPDFError)
      end
    end
  end

  context "Encrypted PDF with an xref stream" do
    let(:filename) {
      pdf_spec_file("encrypted_and_xref_stream")
    }

    it "correctly extracts text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eq("This text is encrypted")
      end
    end

    it "correctly parses indirect objects" do
      PDF::Reader.open(filename) do |reader|
        expect { reader.objects.values }.not_to raise_error
      end
    end

    context "permissions" do
      it "reports what the document allows" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.encrypted?).to eql(true)
          expect(reader.permissions).to have_attributes(
            :print? => true, :print_high_quality? => true, :modify? => true,
            :copy? => true, :annotate? => true, :fill_forms? => true,
            :extract_for_accessibility? => true, :assemble? => true
          )
        end
      end
    end
  end

  context "inline_image" do
    let(:filename) { pdf_spec_file("inline_image") }

    context "PDF with inline images" do
      it "extracts inline images correctly" do
        @browser = PDF::Reader.new(filename)
        @page    = @browser.page(1)

        receiver = PDF::Reader::RegisterReceiver.new
        @page.walk(receiver)

        callbacks = receiver.series(
          :begin_inline_image, :begin_inline_image_data, :end_inline_image
        )

        # inline images should trigger 3 callbacks. The first with no args.
        expect(callbacks[0]).to eql(:name => :begin_inline_image, :args => [])

        # the second with the image header (colorspace, etc)
        expect(callbacks[1]).to eql(
          :name => :begin_inline_image_data,
          :args => [:CS, :RGB, :I, true, :W, 234, :H, 70, :BPC, 8]
        )

        # the last with the image data
        expect(callbacks[2][:name]).to eql :end_inline_image
        image_data =  callbacks[2][:args].first

        expect(image_data).to be_a(String)
        expect(image_data.size).to  eql 49140
        expect(image_data[0,3].unpack("C*")).to   eql [255,255,255]
        expect(image_data[-3,3].unpack("C*")).to  eql [255,255,255]
      end
    end

    context "PDF that repeats the start of a page label range" do
      it "numbers the pages from that range" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.pages.map(&:label)).to eq(["1", "2", "3"])
        end
      end
    end
  end

  context "PDF with a page that has multiple content streams" do
    let(:filename) { pdf_spec_file("content_stream_as_array") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("Arkansas Declaration Relating")
      end
    end
  end

  context "PDF with a junk prefix" do
    let(:filename) { pdf_spec_file("junk_prefix") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eql("This PDF contains junk before the %-PDF marker")
      end
    end
  end

  context "PDF with a 1024 bytes of junk prefix" do
    let(:filename) { pdf_spec_file("junk_prefix_1024") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eql("This PDF contains junk before the %-PDF marker")
      end
    end
  end

  context "PDF that has a cmap entry that uses ligatures" do
    let(:filename) { pdf_spec_file("ligature_integration_sample") }

    it "extracts text correctly" do
      # there are two locations in the following pdf that have the following sequence
      # [ 85,   68,   73,    192,        70]   after cmap translation this should yield
      # [[114], [97], [102], [102, 105], [99]] or more specifically
      # [r,     a,    f,     fi,         c]
      #
      # prior to commit d37b4bf52e243dfb999fa0cda791449c50f6d16d
      # the fi would be returned as f

      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        m = /raffic/.match(page.text)
        expect(m[0].to_s).to eql("raffic")
      end
    end
  end

  context "PDF that has a cmap entry that contains surrogate pairs" do
    let(:filename) { pdf_spec_file("surrogate_pair_integration_sample") }

    it "extracts text correctly" do
      # the following pdf has a sequence in it that requires 32-bit Unicode, pdf requires
      # all text to be stored in 16-bit. To acheive this surrogate-pairs are used. cmap
      # converts the surrogate-pairs back to 32-bit and ruby handles them nicely.
      # the following sequence exists in this pdf page
      # \u{1d475}\u{1d468}\u{1d47a}\u{1d46a}\u{1d468}\u{1d479} => NASCAR
      # these codepoints are in the "Math Alphanumeric Symbols (Italic) section of Unicode"
      #
      # prior to commit d37b4bf52e243dfb999fa0cda791449c50f6d16d
      # pdf-reader would return Nil instead of the correct unicode character
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # 𝑵𝑨𝑺𝑪𝑨𝑹
        utf8_str = [0x1d475, 0x1d468, 0x1d47a, 0x1d46a, 0x1d468, 0x1d479].pack("U*")
        expect(page.text).to include(utf8_str)
      end
    end
  end

  context "PDF with ActualText in marked content" do
    let(:filename) { pdf_spec_file("actual_text_marked_content") }

    it "extracts text correctly using ActualText" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("21.09.2023")
      end
    end

    it "exposes the structure tree" do
      PDF::Reader.open(filename) do |reader|
        document = reader.structure_tree.first

        expect(document.type).to eq(:Document)
        expect(document.language).to eq("en")
        expect(document.children.map(&:type)).to eq([:Div])

        leaf = document.children.first.children.first.children.first
        expect(leaf.type).to eq(:NonStruct)
        expect(leaf.page).to be_a(PDF::Reader::Page)
        expect(leaf.page.number).to eq(1)
      end
    end
  end

  context "PDF with a structure tree" do
    let(:filename) { pdf_spec_file("structure_tree") }

    it "returns role-mapped elements with alt text, actual text, language and page" do
      PDF::Reader.open(filename) do |reader|
        document = reader.structure_tree.first

        expect(document.type).to eq(:Document)
        expect(document.language).to eq("en")
        expect(document.page).to be_a(PDF::Reader::Page)
        expect(document.children.size).to eq(3)

        heading, figure, paragraph = document.children

        expect(heading.type).to eq(:H1)
        expect(heading.alt_text).to eq("fixture for Reader#structure_tree")
        expect(heading.page).to be_a(PDF::Reader::Page)
        expect(heading.page.number).to eq(1)

        expect(figure.type).to eq(:Figure)
        expect(figure.actual_text).to eq("a blue square")
        expect(figure.page).to be_a(PDF::Reader::Page)
        expect(figure.page.number).to eq(1)

        expect(paragraph.type).to eq(:P)
        expect(paragraph.children).to eq([])
        expect(paragraph.page).to be_nil
      end
    end
  end

  context "PDF with ActualText that replaces several glyphs" do
    let(:filename) { pdf_spec_file("actual_text_several_glyphs") }

    it "doesn't add a space after the glyphs" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("Wait…what?")
      end
    end
  end

  context "PDF that uses a standatd font and a ligature" do
    let(:filename) { pdf_spec_file("standard_font_with_a_difference") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("The following word uses a ligature: ﬁve")
      end
    end
  end

  context "cmap_bfrange_multi_codepoint" do
    let(:filename) { pdf_spec_file("cmap_bfrange_multi_codepoint") }

    context "PDF with a ToUnicode CMap that maps ligatures via bfrange to multiple codepoints" do
      it "extracts the ligatures" do
        PDF::Reader.open(filename) do |reader|
          page = reader.page(1)
          expect(page.text).to eq("Netflix five office")
        end
      end
    end

    context "tagged PDF with a language" do
      it "is tagged and reports its language" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.tagged?).to eq(true)
          expect(reader.language).to eq("en")

          document = reader.structure_tree.first
          expect(document.type).to eq(:Document)
          expect(document.children.map(&:type)).to eq([:P])
          expect(document.children.first.page).to be_a(PDF::Reader::Page)
        end
      end
    end
  end

  context "PDF that uses a type1 font that isn't embedded and isn't one of the 14 built-ins" do
    let(:filename) { pdf_spec_file("type1-arial") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("This text uses a Type1 font that isn't embedded")
      end
    end
  end

  context "PDF that uses a TrueType font that isn't embedded and has no metrics" do
    let(:filename) { pdf_spec_file("truetype-arial") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to start_with("This text uses a TrueType font that isn't embedded")
      end
    end
  end

  context "PDF that uses a type3 bitmap font" do
    let(:filename) { pdf_spec_file("type3_font") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("a\nb\nc")
      end
    end
  end

  context "PDF that uses a type3 bitmap font with a rare FontMatrix" do
    let(:filename) { pdf_spec_file("type3_font_with_rare_font_matrix") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("Parallel Genetic Algorithms")
      end
    end
  end

  context "PDF that uses a type3 bitmap font with the glyph names that pdfTeX writes" do
    let(:filename) { pdf_spec_file("type3_font_with_pdftex_glyph_names") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("Ideology as ritual")
      end
    end
  end

  context "PDF with a Type0 font and Encoding is a CMap called OneByteIdentityH" do
    let(:filename) { pdf_spec_file("one-byte-identity") }

    # I'm not 100% confident that we'rr correctly handling OneByteIdentityH files in a way
    # that will always work. It works for the sample file I have though, so that's better than
    # nothing
    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("abc")
      end
    end
  end

  context "PDF with a Type0 font whose embedded CMap maps codes to different CIDs" do
    let(:filename) { pdf_spec_file("type0_font_with_embedded_cmap_cids") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines).to eq([
          "This Type0 font has an embedded CMap that maps codes 0x20 to 0x7E to CIDs 231 to 325,",
          "the half-width Latin glyphs. Its W array makes them half width, so the line below",
          "should be spaced like monospaced text, without wide gaps between the letters.",
          "Half width letters",
        ])
      end
    end

    it "uses the widths of the CIDs" do
      PDF::Reader.open(filename) do |reader|
        run = reader.page(1).runs.last
        expect(run.text).to eq("Half width letters")
        # 18 glyphs at 500 units each, in a 14pt font
        expect(run.width).to be_within(0.01).of(126)
      end
    end
  end

  context "PDF with a Type0 font that uses Identity-H with Adobe-Japan1 CIDs and no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_identity_h_cjk_cids") }

    # A viewer shows "Invoice: 請求書", but we can't map Adobe-Japan1 CIDs to Unicode yet
    it "extracts the text as one box per character" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("▯▯▯▯▯▯▯▯▯▯▯▯")
      end
    end
  end

  context "PDF with a Type0 font that uses 90ms-RKSJ-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_predefined_cjk_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 請求書")
      end
    end
  end

  context "PDF with Type0 fonts that use UniJIS-UCS2-H and UniGB-UTF16-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_predefined_unicode_cmap") }

    it "extracts the CJK text" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines.last(2)).to eq(["請求書", "发票"])
      end
    end
  end

  context "PDF with a Type0 font that uses EUC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_euc_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 請求書")
      end
    end
  end

  context "PDF with a Type0 font that uses GB-EUC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_gb_euc_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 发票")
      end
    end
  end

  context "PDF with a Type0 font that uses GBK-EUC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_gbk_euc_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 發票")
      end
    end
  end

  context "PDF with a Type0 font that uses GBK2K-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_gbk2k_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 发票")
      end
    end
  end

  context "PDF with a Type0 font that uses ETenms-B5-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_etenms_b5_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 發票")
      end
    end
  end

  context "PDF with a Type0 font that uses HKscs-B5-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_hkscs_b5_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 發票")
      end
    end
  end

  context "PDF with a Type0 font that uses KSC-EUC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_ksc_euc_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 청구서")
      end
    end
  end

  context "PDF with a Type0 font that uses KSCms-UHC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_kscms_uhc_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 똠방각하")
      end
    end
  end

  context "PDF with a Type0 font that uses 90msp-RKSJ-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_90msp_rksj_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 請求書")
      end
    end
  end

  context "PDF with a Type0 font that uses ETen-B5-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_eten_b5_h_cmap") }

    it "extracts the ASCII and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Invoice: 發票")
      end
    end
  end

  context "PDF with a Type0 font that uses H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_h_cmap") }

    it "extracts the full width and CJK text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("Ｉｎｖｏｉｃｅ：請求書")
      end
    end
  end

  context "PDF with a Type0 font that uses 90pv-RKSJ-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_90pv_rksj_h_cmap") }

    # The codes are 1 byte for ASCII and 2 bytes for CJK. We can split them but can't decode
    # them, so we get a box per character. A viewer shows "Invoice: 請求書"
    it "extracts the ASCII and CJK text as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("▯" * 12)
      end
    end
  end

  context "PDF with a Type0 font that uses CNS-EUC-H with no ToUnicode" do
    let(:filename) { pdf_spec_file("type0_font_with_cns_euc_h_cmap") }

    # The codes are 1 byte for ASCII and 2 bytes for CJK. We can split them but can't decode
    # them, so we get a box per character. A viewer shows "Invoice: 發票"
    it "extracts the ASCII and CJK text as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.last).to eq("▯" * 11)
      end
    end
  end

  context "PDF with rotated pages that have a CropBox or MediaBox away from 0,0" do
    let(:filename) { pdf_spec_file("rotated_pages_with_offset_boxes") }

    [
      [1, 90, "CropBox"],
      [2, 180, "CropBox"],
      [3, 270, "CropBox"],
      [4, 90, "MediaBox"],
      [5, 180, "MediaBox"],
      [6, 270, "MediaBox"],
    ].each do |number, degrees, box|
      it "extracts the text inside the #{box} when the page is rotated #{degrees} degrees" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(number).text.split(/\n+/)).to eq([
            "First line, Rotate is #{degrees}",
            "Last line, #{box} is not at 0,0",
          ])
        end
      end
    end
  end

  context "PDF with rotated text" do
    let(:filename) { pdf_spec_file("rotated_text") }

    # TODO this spec isn't ideal as our support for extracting rotated text is quite
    #      rubbish. I've added this to ensure we don't throw an exception with
    #      rotated text. It's a start.
    it "extracts text without raising an exception" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text.split("\n").map(&:strip).slice(0,2)).to eq(["°","0"])
      end
    end
  end

  context "PDF with a TJ operator that receives an array starting with a number" do
    let(:filename) { pdf_spec_file("TJ_starts_with_a_number") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text[0,18]).to eq("This file has a TJ")
      end
    end
  end

  context "PDF with a TJ operator that aims to correct for character spacing" do
    let(:filename) { pdf_spec_file("TJ_and_char_spacing") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text.lines.map(&:strip)).to eq(["The big brown fox"] * 3)
      end
    end
  end

  context "PDF with text stretched by the Tz operator" do
    let(:filename) { pdf_spec_file("horizontal_scaling") }

    # without the scaling applied to glyph widths, every letter on the stretched line looks like
    # a separate word (#509)
    it "extracts the stretched text without spaces between letters" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines[3]).to eq("about a regression to original chaos")
        expect(lines[4]).to eq("Back to normal width after the stretched line.")
      end
    end
  end

  context "PDF with text mirrored by -100 Tz and a negative font size" do
    let(:filename) { pdf_spec_file("negative_horizontal_scaling") }

    # the two mirrors cancel out, so the text reads normally. Negative glyph widths used to send
    # the layout into infinite recursion (#676)
    it "extracts the text" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines).to eq([
          "This file draws text with -100 Tz and a negative font size (-12 Tf).",
          "The page is flipped by a 1 0 0 -1 0 200 cm, so y grows downwards.",
          "The mirrors cancel out, so every line reads normally.",
          "Page#text should extract these lines instead of recursing forever (#676).",
        ])
      end
    end
  end

  context "PDF with a font that gives one glyph a negative width" do
    let(:filename) { pdf_spec_file("font_with_negative_glyph_width") }

    # a negative glyph width would make a TextRun that ends before it starts, which page layout
    # can't place (#676). The glyph is treated as zero width, so the zero width filter drops it
    it "extracts the text around the glyph" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines[0]).to eq(
          "This file's font gives one glyph a negative width in its /Widths array."
        )
        expect(lines[1]).to eq("Every glyph is 556 units wide, except the tilde, which is -500.")
        expect(lines[2]).to eq("A negative width")
      end
    end
  end

  context "PDF with glyph baselines that differ by a tiny fraction of a point" do
    let(:filename) { pdf_spec_file("baseline_jitter") }

    # baselines either side of a whole number of points used to stop glyphs merging into runs
    it "merges each line into a single run" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).runs.map(&:text)).to eq([
          "Glyph baselines on the next lines differ by a tiny fraction of a point.",
          "Example Sports Club",
          "c/o The Treasurer, 1 Main Street",
          "Back to a single baseline.",
        ])
      end
    end
  end

  context "PDF with a page that's missing the MediaBox attribute" do
    let(:filename) { pdf_spec_file("mediabox_missing") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text[0,54]).to eq("This page is missing the compulsory MediaBox attribute")
      end
    end

    it "is portrait orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("portrait")
      end
    end

    it "returns correct page dimensions (defaults to portrait US letter)" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.width).to be_within(0.1).of(612)
        expect(page.height).to be_within(0.1).of(792)
      end
    end
  end

  context "PDF using a standard fint and no difference table" do
    let(:filename) { pdf_spec_file("standard_font_with_no_difference") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("This page uses contains a €")
      end
    end
  end

  context "PDF using zapf dingbats" do
    let(:filename) { pdf_spec_file("zapf") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("✄☎✇")
      end
    end
  end

  context "PDF using symbol text" do
    let(:filename) { pdf_spec_file("symbol") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("θρ")
      end
    end
  end

  context "pdflatex" do
    let(:filename) { pdf_spec_file("pdflatex") }

    context "PDF with named destinations in a nested name tree" do
      it "returns every destination with its page, type and position" do
        PDF::Reader.open(filename) do |reader|
          dests = reader.named_destinations

          expect(dests.size).to eq(90)
          expect(dests["Doc-Start"]).to eq(
            PDF::Reader::Destination.new(1, :XYZ, 40.592, 639.814)
          )
          expect(dests["cite.book:bsdrootkit"]).to eq(
            PDF::Reader::Destination.new(10, :XYZ, 303.606, 266.113)
          )
        end
      end
    end

    context "PDF with an outline that links to named destinations" do
      it "resolves each item's named destination" do
        PDF::Reader.open(filename) do |reader|
          outlines = reader.outlines
          data_structures = outlines[4]

          expect(outlines.size).to eq(12)
          expect(data_structures.title).to eq("Data Structures")
          expect(data_structures.destination).to eq(
            PDF::Reader::Destination.new(3, :XYZ, 303.606, 215.825)
          )
          expect(data_structures.children.map(&:title)).to eq(["Lists and Queues", "Hash Tables"])
          expect(data_structures.children.first.destination).to eq(
            reader.named_destinations.fetch("subsection.5.1")
          )
        end
      end
    end

    context "PDF with links to named destinations and URLs" do
      it "resolves each link's destination" do
        PDF::Reader.open(filename) do |reader|
          links = reader.page(1).annotations

          expect(links.map(&:uri).first(2)).to eq(
            ["mailto:lastewart@swin.edu.au", "mailto:jhealy@swin.edu.au"]
          )
          expect(links[2].rect.to_a).to eq([157.431, 575.636, 164.405, 586.52])
          expect(links[2].destination).to eq(reader.named_destinations.fetch("cite.www:newtcp"))
          expect(links[2].destination).to eq(
            PDF::Reader::Destination.new(10, :XYZ, 303.606, 464.834)
          )
        end
      end
    end
  end

  context "PDF with named destinations in the PDF 1.1 catalog Dests dictionary" do
    let(:filename) { pdf_spec_file("named_destinations_catalog_dests") }

    it "returns every destination with its page, type and position" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.named_destinations).to eq(
          "page-one-top" => PDF::Reader::Destination.new(1, :XYZ, 40, 180),
          "page-one-no-type" => PDF::Reader::Destination.new(1, :XYZ, nil, nil),
          "page-two-fit" => PDF::Reader::Destination.new(2, :Fit, nil, nil),
          "page-two-heading" => PDF::Reader::Destination.new(2, :FitH, nil, 120),
          "page-two-box" => PDF::Reader::Destination.new(2, :FitR, 40, 150),
          "page-two-by-index" => PDF::Reader::Destination.new(2, :Fit, nil, nil),
        )
      end
    end
  end

  context "PDF with an outline that links to pages directly" do
    let(:filename) { pdf_spec_file("outline") }

    it "returns the nested outline with each item's page" do
      tree = lambda { |items|
        items.map { |item|
          page_number = item.destination && item.destination.page_number
          [item.title, page_number, tree.call(item.children)]
        }
      }

      PDF::Reader.open(filename) do |reader|
        expect(tree.call(reader.outlines)).to eq([
          ["Section 1", 1, [["Page 2", 2, []], ["Page 3", 3, []]]],
          ["Section 2", 4, [["Page 5", 5, []], ["Subsection 2.1", 6, [["Page 7", 7, []]]]]],
          ["Section 3", 8, [["Page 9", 9, []]]],
          ["Page 10", 10, []],
          ["Section without link", nil, [["Page without link", nil, []]]],
        ])
        expect(reader.outlines.first.destination.type).to eq(:Fit)
      end
    end
  end

  context "cairo-basic" do
    let(:filename) { pdf_spec_file("cairo-basic") }

    context "PDF with no named destinations" do
      it "returns an empty Hash" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.named_destinations).to eq({})
        end
      end

      it "returns an empty outline" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.outlines).to eq([])
        end
      end
    end

    context "PDF with no annotations" do
      it "returns an empty Array" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).annotations).to eq([])
        end
      end
    end

    context "PDF with no page labels" do
      it "returns nil" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.page(1).label).to be_nil
        end
      end
    end

    context "PDF with no form" do
      it "returns no form fields" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.form_fields).to eq([])
        end
      end
    end
  end

  context "PDF with annotations" do
    let(:filename) { pdf_spec_file("annotations") }

    it "returns each annotation on the page, skipping one with no Rect" do
      PDF::Reader.open(filename) do |reader|
        summary = reader.page(1).annotations.map { |annot|
          [annot.subtype, annot.rect.to_a, annot.contents, annot.uri, annot.destination]
        }
        expect(summary).to eq([
          [:Link, [70, 696, 360, 712], nil, "https://example.com/", nil],
          [:Link, [70, 666, 400, 682], nil, nil, PDF::Reader::Destination.new(2, :XYZ, 72, 720)],
          [:Link, [70, 636, 420, 652], nil, nil, PDF::Reader::Destination.new(2, :Fit, nil, nil)],
          [:Text, [480, 605, 500, 625], "Grüße from a comment", nil, nil],
        ])
      end
    end

    it "rotates rects on a rotated page to line up with the text under them" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(2)
        link = page.annotations.first

        expect(link.uri).to eq("https://example.com/rotated")
        expect(page.runs(rect: link.rect).map(&:text)).to eq(["Linked text"])
      end
    end
  end

  context "clearscan" do
    let(:filename) { pdf_spec_file("clearscan") }

    context "PDF with an empty MarkInfo and no language" do
      it "isn't tagged and has no language" do
        PDF::Reader.open(filename) do |reader|
          expect(reader.tagged?).to eq(false)
          expect(reader.language).to be_nil
        end
      end
    end

    context "Scanned PDF with invisible text added by ClearScan" do
      it "extracts text correctly" do
        PDF::Reader.open(filename) do |reader|
          page = reader.page(1)
          # ClearScan writes a space glyph inside "ClearScan" and moves the next glyph back over it
          expect(page.text).to eq("This document was scanned and then OCRd with Adobe ClearS can")
        end
      end
    end
  end

  context "PDF with page labels" do
    let(:filename) { pdf_spec_file("page_labels") }

    it "labels each page from the range it falls in" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.pages.map(&:label)).to eq(["Cover", "i", "ii", "1", "2", "A-8", "Z", "AA"])
      end
    end
  end

  context "PDF with a form" do
    let(:filename) { pdf_spec_file("forms") }

    it "returns each field with its values and pages" do
      PDF::Reader.open(filename) do |reader|
        summary = reader.form_fields.map { |field|
          [field.name, field.type, field.value, field.default_value, field.page_numbers]
        }
        expect(summary).to eq([
          ["name", :Tx, "Zoë Smith", nil, [1]],
          ["address.street", :Tx, "1 Main St", "Unknown", [1]],
          ["address.city", :Tx, "Melbourne\nVictoria", "Unknown", [1]],
          ["contact", :Btn, :email, nil, [1, 2]],
          ["agree", :Btn, :Off, nil, [1]],
          ["toppings", :Ch, ["cheese", "pineapple"], ["cheese"], [2]],
          ["signature", :Sig, nil, nil, [2]],
        ])
      end
    end

    it "returns the options of a list, with the text shown for each" do
      PDF::Reader.open(filename) do |reader|
        toppings = reader.form_fields.find { |field| field.name == "toppings" }
        expect(toppings.options).to eq(
          "cheese" => "cheese", "ham" => "Leg ham", "pineapple" => "pineapple"
        )
      end
    end

    it "describes each field with its flags, including ones inherited from a group" do
      PDF::Reader.open(filename) do |reader|
        predicates = [
          :read_only?, :required?, :checkbox?, :radio_button?, :multiline?, :list_box?,
          :multi_select?
        ]
        summary = reader.form_fields.map { |field|
          [field.name, predicates.select { |name| field.public_send(name) }]
        }
        expect(summary).to eq([
          ["name", [:required?]],
          ["address.street", [:read_only?]],
          ["address.city", [:multiline?]],
          ["contact", [:radio_button?]],
          ["agree", [:checkbox?]],
          ["toppings", [:list_box?, :multi_select?]],
          ["signature", []],
        ])
      end
    end
  end

  context "PDF with a form whose fields are also widget annotations" do
    let(:filename) { pdf_spec_file("mediabox_and_cropbox_are_references") }

    it "returns each empty field" do
      PDF::Reader.open(filename) do |reader|
        summary = reader.form_fields.map { |field| [field.name, field.type, field.value] }
        expect(summary).to eq([
          ["full_name", :Tx, nil], ["date", :Tx, nil], ["Signature72", :Sig, nil]
        ])
      end
    end
  end

  context "PDF with a form that is also described with XFA" do
    let(:filename) { pdf_spec_file("cross_ref_stream") }

    it "returns the fields of the ordinary form, with their full names" do
      PDF::Reader.open(filename) do |reader|
        fields = reader.form_fields
        expect(fields.size).to eq(45)
        expect(fields.first(2).map { |field| [field.name, field.type, field.value] }).to eq([
          ["F[0].#subform[0].CheckBox1[0]", :Btn, :Off],
          ["F[0].#subform[0].CheckBox2[0]", :Btn, :Off],
        ])
      end
    end
  end

  context "PDF with invisible digits drawn in front of amounts" do
    let(:filename) { pdf_spec_file("invisible_text_overlapping_amounts") }

    it "includes the invisible text by default" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(1).text
        expect(text).to include("650.00")
        expect(text).to include("675.00")
      end
    end

    # without the option, the invisible 6 turns 50.00 into 650.00 (#290)
    it "drops the invisible text when asked to" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(1).text(skip_invisible: true)
        expect(text).to match(/Overlapping: +50\.00/)
        expect(text).to match(/Touching: +75\.00/)
        expect(text).not_to include("650.00")
        expect(text).not_to include("675.00")
      end
    end
  end

  context "PDF with text that contains a control char" do
    let(:filename) { pdf_spec_file("times-with-control-character") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("This text includes an ASCII control")
      end
    end
  end

  context "PDF where the top-level Pages object has no Type" do
    let(:filename) { pdf_spec_file("pages_object_missing_type") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("The top level Pages object has no Type")
      end
    end
  end

  context "PDF where the entries in a Kids array are direct objects, rather than indirect" do
    let(:filename) { pdf_spec_file("kids-as-direct-objects") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("page 1")
      end
    end
  end

  context "PDF with text positioned at 0,0" do
    let(:filename) { pdf_spec_file("minimal") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("Hello World")
      end
    end
  end

  context "PDF with bad xref: using 1 not 0" do
    let(:filename) { pdf_spec_file("minimal-xref-1") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("Hello World")
      end
    end
  end

  context "PDF with octal data" do
    let(:filename) { pdf_spec_file("octal101") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("A ]A[")
      end
    end
  end

  context "PDF with octal data" do
    let(:filename) { pdf_spec_file("octal74") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("<  ]<8[")
      end
    end
  end

  context "PDF with CR line-wrapped text" do
    let(:filename) { pdf_spec_file("textwrapcr") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("aaaa bbbb")
      end
    end
  end

  context "PDF with LF line-wrapped text" do
    let(:filename) { pdf_spec_file("textwraplf") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("aaaa bbbb")
      end
    end
  end

  context "PDF with CRLF line-wrapped text" do
    let(:filename) { pdf_spec_file("textwrapcrlf") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("aaaabbbb")
      end
    end
  end

  context "PDF with LFCR line-wrapped text" do
    let(:filename) { pdf_spec_file("textwraplfcr") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("aaaabbbb")
      end
    end
  end

  context "PDF with MediaBox specified as an indirect object" do
    let(:filename) { pdf_spec_file("indirect_mediabox") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq("The MediaBox for this page is specified via an indirect object")
      end
    end
  end

  context "PDF with overlapping chars to achieve fake bold effect" do
    let(:filename) { pdf_spec_file("overlapping-chars-xy-fake-bold") }
    let(:text) {
      "Some characters that overlap with different X and Y to achieve a fake bold effect"
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end
  end

  context "PDF with overlapping chars (same Y pos) to achieve fake bold effect" do
    let(:filename) { pdf_spec_file("overlapping-chars-x-fake-bold") }
    let(:text) {
      "Some characters that overlap with different X to achieve a fake bold effect"
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end
  end

  context "PDF with 180 page rotation followed by matrix transformations to undo it" do
    let(:filename) { pdf_spec_file("rotate-180") }
    let(:text) {
      "This text is rendered upside down\nand then the page is rotated"
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # Pitstop numbers
    #
    # u -437.08, -68.018
    # p -431.054, -70.4555
    # s -424.851, -68.018
    # i -420.4, -67.9
    # d -416.918, -68.018
    # e -410.978, -68.018
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(-438, -68, -405, -62)
        )
        expect(some_runs.size).to eql(7)
        expect(some_runs[0].text).to eql("u")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(-437.24, -67.9))
        expect(some_runs[1].text).to eql("p")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(-431.24, -67.9))
        expect(some_runs[2].text).to eql("s")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(-425.34, -67.9))
        expect(some_runs[3].text).to eql("i")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(-420.65, -67.9))
        expect(some_runs[4].text).to eql("d")
        expect(some_runs[4].origin).to be_close_to(PDF::Reader::Point.new(-417.35, -67.9))
        expect(some_runs[5].text).to eql("e")
        expect(some_runs[5].origin).to be_close_to(PDF::Reader::Point.new(-411.26, -67.9))
        expect(some_runs[6].text).to eql(" ")
      end
    end

    it "is portrait orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("portrait")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 portrait
        expect(page.width).to be_within(0.1).of(595.30)
        expect(page.height).to be_within(0.1).of(841.88)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin.x).to be_within(0.1).of(-595.30)
        expect(page.origin.y).to be_within(0.1).of(-841.88)
      end
    end
  end

  context "PDF with page rotation of 270 degrees followed by matrix transformations to undo it" do
    let(:filename) { pdf_spec_file("rotate-then-undo") }
    let(:text) {
      "This page uses matrix transformations to print text sideways, " +
      "then has a Rotate key to fix it"
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # Pitstop Numbers
    #
    # T -570.28, 750.95
    # h -560.86, 750.95
    # i -553.38, 750.95
    # s -550.68, 750.76
    #
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(-572, 749, -545, 760)
        )
        expect(some_runs.size).to eql(4)
        expect(some_runs[0].text).to eql("T")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(-570.24, 750.95))
        expect(some_runs[1].text).to eql("h")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(-561.95, 750.95))
        expect(some_runs[2].text).to eql("i")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(-554.40, 750.95))
        expect(some_runs[3].text).to eql("s")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(-551.39, 750.95))
      end
    end

    it "is portrait orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("portrait")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 portrait
        expect(page.width).to be_within(0.1).of(595.30)
        expect(page.height).to be_within(0.1).of(841.88)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin.x).to be_within(0.1).of(-595.30)
        expect(page.origin.y).to be_within(0.1).of(0)
      end
    end
  end

  context "PDF with 270° page rotation and matrix transformations within BT block to undo" do
    let(:filename) { pdf_spec_file("rotate-270-then-undo-inside-bt") }
    let(:text) { "This page is rotated 270 degrees" }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # Pitstop numbers
    #
    # T -320.736, 534
    # h -312.408, 534
    # i -305.796, 534
    # s -303.408, 533.832
    #
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(-322, 534, -300, 550)
        )
        expect(some_runs.size).to eql(4)
        expect(some_runs[0].text).to eql("T")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(-320.2, 534.5))
        expect(some_runs[1].text).to eql("h")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(-312.86, 534.5))
        expect(some_runs[2].text).to eql("i")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(-306.19, 534.5))
        expect(some_runs[3].text).to eql("s")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(-303.532, 534.5))
      end
    end

    it "is portrait orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("portrait")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 portrait
        expect(page.width).to be_within(0.1).of(595.30)
        expect(page.height).to be_within(0.1).of(841.88)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin.x).to be_within(0.1).of(-595.30)
        expect(page.origin.y).to be_within(0.1).of(0)
      end
    end
  end

  context "PDF with page rotation of 90 degrees followed by matrix transformations to undo it" do
    let(:filename) { pdf_spec_file("rotate-90-then-undo") }
    let(:text) {
      "1: This PDF has Rotate:90 in the page metadata\n" +
      "2: to get a landscape layout, and then uses matrix\n" +
      "3: transformation to rotate the text back to normal"
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to eq(text)
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # Pitstop numbers
    #
    # T 287.298, -45.49
    # h 295.626, -45.49
    # i 302.238, -45.49
    # s 304.626, -45.658
    #
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(285, -47, 310, -35)
        )
        expect(some_runs.size).to eql(4)
        expect(some_runs[0].text).to eql("T")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(287.33, -45.49))
        expect(some_runs[1].text).to eql("h")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(294.66, -45.49))
        expect(some_runs[2].text).to eql("i")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(301.33, -45.49))
        expect(some_runs[3].text).to eql("s")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(304, -45.49))
      end
    end

    it "is portrait landscape" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("landscape")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 landscape
        expect(page.width).to be_within(0.1).of(842)
        expect(page.height).to be_within(0.1).of(595)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin.x).to be_within(0.1).of(0)
        expect(page.origin.y).to be_within(0.1).of(-595)
      end
    end
  end

  context "PDF with page rotation of 90 degrees followed by matrix transformations to undo it" do
    let(:filename) { pdf_spec_file("rotate-90-then-undo-with-br-text") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.text).to include("This PDF has Rotate:90 in the page")
        expect(page.text).to include("metadata to get a landscape layout")
        expect(page.text).to include("and text in bottom right quadrant")
      end
    end

    # This spec assumes high precision in our glyph positioning calcualtions. It's likely
    # that the specific x,y co-ords tested here might change a bit over time as small bugs
    # in glyph positioning are ironed out (kerning, etc). I still think this test is worthwhile,
    # to confirm the positions don't change unintentionally.
    #
    # Pitstop Numbers
    #
    # p 216.026, -525.906
    # a 222.398, -523.578
    # g 228.986, -525.906
    # e 235.682, -523.578
    #
    it "extracts individual chars with correct positions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        some_runs = page.runs(
          merge: false,
          rect: PDF::Reader::Rectangle.new(212, -524, 239, -520)
        )
        expect(some_runs.size).to eql(4)
        expect(some_runs[0].text).to eql("p")
        expect(some_runs[0].origin).to be_close_to(PDF::Reader::Point.new(215.06, -523.41))
        expect(some_runs[1].text).to eql("a")
        expect(some_runs[1].origin).to be_close_to(PDF::Reader::Point.new(221.73, -523.41))
        expect(some_runs[2].text).to eql("g")
        expect(some_runs[2].origin).to be_close_to(PDF::Reader::Point.new(228.41, -523.41))
        expect(some_runs[3].text).to eql("e")
        expect(some_runs[3].origin).to be_close_to(PDF::Reader::Point.new(235.08, -523.41))
      end
    end

    it "is landscape orientation" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.orientation).to eql("landscape")
      end
    end

    it "returns correct page dimensions" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        # A4 landscape
        expect(page.width).to be_within(0.1).of(842)
        expect(page.height).to be_within(0.1).of(595)
      end
    end

    it "returns correct origin" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.origin.x).to be_within(0.1).of(0)
        expect(page.origin.y).to be_within(0.1).of(-595)
      end
    end
  end

  context "PDF with /Prev 0 trailer entry" do
    let(:filename) { pdf_spec_file("prev0") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql("aaaa bbbb")
      end
    end
  end

  context "Content stream with indirect object for filters array" do
    let(:filename) { pdf_spec_file("stream-with-indirect-filters") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql(
          "The content stream for this page stores the filter in an indirect object"
        )
      end
    end
  end

  context "Content stream with indirect objects for a filter and decode parms" do
    let(:filename) { pdf_spec_file("stream-with-indirect-decode-parms") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql(
          "The content stream for this page has an indirect filter and indirect decode parms"
        )
      end
    end
  end

  context "Content stream with a float length" do
    let(:filename) { pdf_spec_file("stream-with-float-length") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql(
          "The content stream for this page has a float length"
        )
      end
    end
  end

  context "Content stream with indirect objects for length and filter in an object stream" do
    let(:filename) { pdf_spec_file("stream-with-length-and-filter-in-object-stream") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eql(
          "The length and filter for this content stream are in an object stream"
        )
      end
    end
  end

  context "PDF with text outside the CropBox and MediaBox" do
    let(:filename) { pdf_spec_file("text_outside_cropbox_and_mediabox") }

    it "returns the correct rectangles for the page 1" do
      PDF::Reader.open(filename) do |reader|
        page = reader.page(1)
        expect(page.rectangles[:MediaBox]).to eq(PDF::Reader::Rectangle.new(0, 0, 612, 792))
        expect(page.rectangles[:CropBox]).to eq(PDF::Reader::Rectangle.new(100, 100, 412, 592))
      end
    end

    it "by default only extracts text inside the CropBox" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(1).text
        expect(text).to include("This text is inside the CropBox")
        expect(text).to_not include("Between CropBox and MediaBox")
        expect(text).to_not include("Outside MediaBox")
      end
    end

    it "by default only extracts runs inside the CropBox" do
      PDF::Reader.open(filename) do |reader|
        text_from_runs = reader.page(1).runs.map(&:text).join(" ")
        expect(text_from_runs).to include("This text is inside the CropBox")
        expect(text_from_runs).to_not include("Between CropBox and MediaBox")
        expect(text_from_runs).to_not include("Outside MediaBox")
      end
    end

    it "can extract text between CropBox and MediaBox with a custom option" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(1).text(rect: PDF::Reader::Rectangle.new(0, 0, 612, 792))
        expect(text).to include("This text is inside the CropBox")
        expect(text).to include("Between CropBox and MediaBox")
        expect(text).to_not include("Outside MediaBox")
      end
    end

    it "can extract runs between CropBox and MediaBox with a custom option" do
      mediabox = PDF::Reader::Rectangle.new(0, 0, 612, 792)
      PDF::Reader.open(filename) do |reader|
        text_from_runs = reader.page(1).runs(rect: mediabox).map(&:text).join(" ")
        expect(text_from_runs).to include("This text is inside the CropBox")
        expect(text_from_runs).to include("Between CropBox and MediaBox")
        expect(text_from_runs).to_not include("Outside MediaBox")
      end
    end

    # This currently doesn't work - PDF::Reader::PageLayout skips text that's outside the MediaBox
    # I'm not sure we want it to work either, but I'm adding it as a pending spec for completeness
    # while I consider the best options
    it "can extract text outside the MediaBox with a custom option"

    it "can extract runs outside the MediaBox with a custom option" do
      larger_than_mediabox = PDF::Reader::Rectangle.new(0, 0, 900, 900)
      PDF::Reader.open(filename) do |reader|
        text_from_runs = reader.page(1).runs(rect: larger_than_mediabox).map(&:text).join(" ")
        expect(text_from_runs).to include("This text is inside the CropBox")
        expect(text_from_runs).to include("Between CropBox and MediaBox")
        expect(text_from_runs).to include("Outside MediaBox")
      end
    end
  end

  context "PDF with different font sizes" do
    let(:filename) { pdf_spec_file("font_sizes") }

    it "extracts font sizes correctly" do
      PDF::Reader.open(filename) do |reader|
        text_runs = reader.page(1).runs
        expect(text_runs.size).to eql(4)
        expect(text_runs.map(&:font_size)).to eql([90.0, 90.0, 12.0, 12.0])
      end
    end

    it "excludes text by font size" do
      PDF::Reader.open(filename) do |reader|
        filter = {font_size: {greater_than: 20}}
        expect(reader.page(1).text(exclude: filter)).to eql("small1\nsmall2")
      end
    end

    it "includes only text by font size" do
      PDF::Reader.open(filename) do |reader|
        filter = {font_size: {greater_than: 20}}
        expect(reader.page(1).text(only: filter)).to eql("BIG1\nBIG2")
      end
    end

    it "excludes text when including text" do
      PDF::Reader.open(filename) do |reader|
        filter = {text: {include: "1"}}
        expect(reader.page(1).text(exclude: filter)).to eql("BIG2\nsmall2")
      end
    end
  end

  context "PDF with a ToUnicode of the wrong type" do
    let(:filename) { pdf_spec_file("tounicode-wrong-type") }

    it "succesfully extracts text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to start_with("This file has an invalid ToUnicode entry.")
      end
    end
  end

  context "PDF with a ToUnicode of the wrong type and behind an indirect object" do
    let(:filename) { pdf_spec_file("tounicode-wrong-type-indirect") }

    it "succesfully extracts text" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to start_with("This file has an invalid ToUnicode entry.")
      end
    end
  end

  context "PDF with a ToUnicode CMap that doesn't map every code the font uses" do
    let(:filename) { pdf_spec_file("tounicode_cmap_with_missing_codes") }

    # codes missing from the CMap used to be dropped, so only "PDF" was extracted (#216)
    it "extracts the unmapped characters using the font's encoding" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(1).text
        expect(text).to include(
          "This font has a ToUnicode CMap that only maps the letters P, D and F."
        )
        expect(text).to include(
          "WinAnsiEncoding. pdf-reader used to drop them, and extracted only PDF (#216)."
        )
      end
    end
  end

  context "PDF with a symbolic TrueType font that has no Encoding" do
    let(:filename) { pdf_spec_file("truetype_symbolic_mac_roman") }

    # the codes were read as StandardEncoding, which has no accented letters (#216)
    it "extracts the accented letters as Mac Roman" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("Jméno, vystavení, Neplátce, Ä Ö Ü ß ç ñ")
      end
    end
  end

  context "PDF with object 1 as a free entry in the xref table" do
    let(:filename) { pdf_spec_file("free_object_1_in_xref") }

    it "correctly reads the page count" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page_count).to eql(1)
      end
    end
  end

  context "PDF with PostScript-style CMap fonts containing def keywords in dictionaries" do
    let(:filename) { pdf_spec_file("postscript_cmap_test") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        text = reader.pages.first.text
        expect(text).to include("ABC")
      end
    end
  end

  context "PDF with a difference table that maps to an unmatched utf16 surrogate" do
    let(:filename) { pdf_spec_file("difference_table_with_unmatched_utf16_surrogate") }

    it "extracts text correctly, replacing the invalid glyph with a placeholder" do
      PDF::Reader.open(filename) do |reader|
        text = reader.pages.first.text
        expect(text).to include("This file has")
        expect(text).to include("▯")
      end
    end
  end

  context "PDF with a difference table that contains notdef" do
    let(:filename) { pdf_spec_file("differences_with_notdef") }

    it "extracts text correctly, replacing the a with an accented a" do
      PDF::Reader.open(filename) do |reader|
        text = reader.pages.first.text
        expect(text).to include("This file hás á Differences máp thát áccents the á")
      end
    end
  end

  context "PDF with accented letters drawn in a different font to the rest of the word" do
    let(:filename) { pdf_spec_file("osx_print_unicode") }

    # Its CJK fonts use Identity-H with Adobe CJK CIDs and no ToUnicode. We can't map those
    # CIDs to Unicode without Adobe's data, so they extract as boxes rather than wrong letters.
    it "extracts the Chinese text in its Adobe-GB1 font as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(2).text).to match(/ZHANG Ziyi \(actress\) +▯▯ +▯▯▯$/)
      end
    end

    it "extracts the Japanese text in its Adobe-Japan1 font as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(4).text).to match(/MORI Ogai \(author\) +▯▯ +▯▯▯$/)
      end
    end

    it "extracts the Korean text in its Adobe-Korea1 font as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(4).text).to match(/AHN Sung-Gi \(actor\) +▯▯▯▯ +▯▯▯$/)
      end
    end

    it "extracts the Chinese text in its Adobe-CNS1 font as boxes" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(5).text).to match(/Hsu Chi \(actress\) +▯▯ +▯▯$/)
      end
    end

    it "extracts each word without spaces around the accented letters" do
      PDF::Reader.open(filename) do |reader|
        text = reader.page(5).text
        expect(text).to include("Ľudovít Štúr")
        expect(text).to include("Frane Milčinski - Ježek")
      end
    end
  end

  context "PDF with superscripts and subscripts" do
    let(:filename) { pdf_spec_file("sub_superscripts") }

    it "keeps them in their own runs" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).runs.map(&:text)).to include(
          "Water is H", "2", "O and energy is E = mc"
        )
      end
    end

    it "renders them next to the text they belong to, in their Unicode forms" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text.lines.map(&:strip)).to include(
          "Water is H₂O and energy is E = mc².",
          "Crystals in the P2₁ space group.",
          "As the court held.³ The next sentence.",
          "PAGE_SIZES = [1, 2]",
        )
      end
    end

    it "keeps them as the characters they're drawn with when unicode_scripts is false" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text(unicode_scripts: false).lines.map(&:strip)).to include(
          "Water is H2O and energy is E = mc2.",
          "Crystals in the P21 space group.",
          "As the court held.3 The next sentence.",
        )
      end
    end

    it "leaves a subscript as it is when Unicode has no form for one of its characters" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("The Rmerge value has no Unicode subscript g.")
      end
    end

    it "keeps a much larger glyph apart from the text next to it" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to include("*   A large glyph stays apart from its text.")
      end
    end
  end

  context "PDF 2.0 file with a UTF-8 title" do
    let(:filename) { pdf_spec_file("pdf20_utf8_title") }

    # PDF 2.0 allows text strings in UTF-8, marked by a leading EF BB BF
    it "extracts the title without the byte order mark" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.pdf_version).to eq(2.0)
        expect(reader.info).to eq(:Title => "Café – 東京")
      end
    end

    it "extracts the text" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines.first).to eq("This is a PDF 2.0 file with one page.")
      end
    end
  end

  context "PDF with a LZW compressed page that has EarlyChange set to 0" do
    let(:filename) { pdf_spec_file("lzw_early_change_0") }

    it "extracts the text" do
      PDF::Reader.open(filename) do |reader|
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines.first).to eq("The content of this page is compressed with LZW.")
        expect(lines.last).to eq("This is line 40 of 40.")
      end
    end
  end

  context "PDF with page rotation of -90 degrees" do
    let(:filename) { pdf_spec_file("rotate-minus-90") }
    let(:text) {
      "This page has Rotate set to -90 in its page dictionary.\n" +
      "The PDF specification allows any integer multiple of 90 for Rotate.\n" +
      "A rotation of -90 degrees is equivalent to 270 degrees clockwise."
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eq(text)
      end
    end
  end

  context "PDF with page rotation of 450 degrees" do
    let(:filename) { pdf_spec_file("rotate-450") }
    let(:text) {
      "This page has Rotate set to 450 in its page dictionary.\n" +
      "The PDF specification allows any integer multiple of 90 for Rotate.\n" +
      "A rotation of 450 degrees is equivalent to 90 degrees clockwise."
    }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eq(text)
      end
    end
  end

  context "PDF with a font that names glyph variants, like one.oldstyle and a.sc" do
    let(:filename) { pdf_spec_file("glyph_names_with_suffixes") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eq("Small Caps 1984")
      end
    end
  end

  context "PDF with an xref stream whose /W array omits the type field" do
    let(:filename) { pdf_spec_file("xref_stream_default_type") }

    it "extracts text correctly" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page_count).to eq(1)
        lines = reader.page(1).text.lines.map(&:strip).reject(&:empty?)
        expect(lines).to eq([
          "This PDF has a cross-reference stream with /W [0 2 0].",
          "When the first width is 0, the type field defaults to 1.",
        ])
      end
    end
  end

  context "PDF with Thai vowel signs and tone marks, which have no width" do
    let(:filename) { pdf_spec_file("cairo-unicode") }

    it "extracts the marks with the characters they're drawn on" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(3).text).to include("แผ่นดินฮั่นเสื่อมโทรมแสนสังเวช")
      end
    end
  end

  context "PDF with Hindi and Khmer vowel signs that have no width" do
    let(:filename) { pdf_spec_file("distiller_unicode") }

    it "extracts the vowel signs with the characters they're drawn on" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(2).text).to include("ប្រទេស កម្ពុជា")
        expect(reader.page(3).text).to include("माधुरी")
      end
    end
  end

  context "PDF with Latin text where the accents are combining marks that have no width" do
    let(:filename) { pdf_spec_file("zero_width_combining_accents") }

    it "extracts the accents with the letters they're drawn on" do
      PDF::Reader.open(filename) do |reader|
        expect(reader.page(1).text).to eq("Cafe\u0301 cre\u0300me, nai\u0308ve fac\u0327ade")
      end
    end
  end
end
