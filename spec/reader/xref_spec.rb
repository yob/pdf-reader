# typed: false
# coding: utf-8

# expose the xrefs hash inside the XRef class so we can ensure it's built correctly
class PDF::Reader::XRef
  attr_reader :xref
end

describe PDF::Reader::XRef do
  describe "initilisation" do
    context "with cairo-basic.pdf" do
      context "as a File" do
        it "loads all xrefs correctly" do
          filename = File.new(pdf_spec_file("cairo-basic"))
          tbl      = PDF::Reader::XRef.new(filename)
          # 1 xref table with 16 items (ignore the first)
          expect(tbl.xref.keys.size).to eql(15)
        end
      end
      context "as a StringIO" do
        it "loads all xrefs correctly" do
          data = StringIO.new(File.binread(pdf_spec_file("cairo-basic")))
          tbl  = PDF::Reader::XRef.new(data)
          # 1 xref table with 16 items (ignore the first)
          expect(tbl.xref.keys.size).to eql(15)
        end
      end
    end
    context "with cairo-unicode.pdf" do
      context "as a File" do
        it "loads all xrefs correctly" do
          file = File.new(pdf_spec_file("cairo-unicode"))
          tbl  = PDF::Reader::XRef.new(file)
          # 1 xref table with 58 items (ignore the first)
          expect(tbl.xref.keys.size).to eql(57)
        end
      end
      context "as a StringIO" do
        it "loads all xrefs correctly from a StringIO" do
          data = StringIO.new(File.binread(pdf_spec_file("cairo-unicode")))
          tbl  = PDF::Reader::XRef.new(data)
          # 1 xref table with 58 items (ignore the first)
          expect(tbl.xref.keys.size).to eql(57)
        end
      end
    end

    context "with openoffice-2.2.pdf" do
      it "loads all xrefs correctly" do
        @file = File.new(pdf_spec_file("openoffice-2.2"))
        @tbl = PDF::Reader::XRef.new(@file)
        # 1 xref table with 29 items (ignore the first)
        expect(@tbl.xref.keys.size).to eql(28)
      end
    end

    context "with pdflatex.pdf" do
      it "loads all xrefs correctly" do
        @file = File.new(pdf_spec_file("pdflatex"))
        @tbl = PDF::Reader::XRef.new(@file)
        # 1 xref table with 360 items (but a bunch are ignored)
        expect(@tbl.xref.keys.size).to eql(353)
      end
    end

    context "with xref_subsecetions.pdf" do
      context "with multiple xref sections with subsections and xref streams" do
        it "loads all xrefs correctly" do
          @file = File.new(pdf_spec_file("xref_subsections"))
          @tbl = PDF::Reader::XRef.new(@file)
          expect(@tbl.xref.keys.size).to eql(539)
        end

        # object 116 is in object stream 536 according to the /XRefStm section, and
        # object stream 7 according to a section reached by /Prev
        it "prefers the /XRefStm entries over the /Prev entries" do
          @file = File.new(pdf_spec_file("xref_subsections"))
          @tbl = PDF::Reader::XRef.new(@file)
          expect(@tbl.xref[116][0]).to eql(PDF::Reader::Reference.new(536, 0))
        end
      end
    end

    context "with no_trailer.pdf" do
      it "raises an error when attempting to locate the xref table" do
        @file = File.new(pdf_spec_file("no_trailer"))
        expect {
          PDF::Reader::XRef.new(@file)
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end

    context "with trailer_is_not_a_dict.pdf" do
      it "raises an error when attempting to locate the xref table" do
        @file = File.new(pdf_spec_file("trailer_is_not_a_dict"))
        expect {
          PDF::Reader::XRef.new(@file)
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end

    context "with cross_ref_stream.pdf" do
      let!(:file) { File.new(pdf_spec_file("cross_ref_stream"))}
      subject     { PDF::Reader::XRef.new(file)}

      it "correctly loads all object locations" do
        # 1 xref stream with 344 items (ignore the 17 free objects)
        expect(subject.xref.keys.size).to eql(327)
      end

      it "loads type 1 objects references" do
        expect(subject.xref[66][0]).to eql(298219)
      end

      it "loads type 2 objects references" do
        expect(subject.xref[281][0]).to eql(PDF::Reader::Reference.new(341,0))
      end
    end

    context "with cross_ref_stream.pdf" do
      let!(:file) { File.new(pdf_spec_file("cross_ref_stream"))}
      subject     { PDF::Reader::XRef.new(file)}

      it "raises an error when attempting to load an invalid xref stream" do
        expect do
          subject.send(:load_xref_stream, PDF::Reader::Stream.new({:Subject=>"\xFE\xFF"}, ""))
        end.to raise_exception(PDF::Reader::MalformedPDFError)
      end
    end

    context "with an xref table subsection count larger than the file" do
      let(:pdf) {
        body = "%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n"
        body + "xref\n0 1000000000000\nstartxref\n#{body.bytesize}\n%%EOF\n"
      }

      it "raises an error instead of looping over every claimed entry" do
        expect {
          PDF::Reader::XRef.new(StringIO.new(pdf))
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end

    context "with xref_prev_long_chain.pdf" do
      # 10,000 xref tables chained by /Prev, where only the oldest lists any objects
      it "loads every section without overflowing the stack" do
        File.open(pdf_spec_file("xref_prev_long_chain")) do |file|
          tbl = PDF::Reader::XRef.new(file)
          expect(tbl.xref.keys).to eql([1, 2])
        end
      end
    end

    context "with zeroed_xref_entry.pdf" do
      let!(:file) { File.new(pdf_spec_file("zeroed_xref_entry"))}
      subject     { PDF::Reader::XRef.new(file)}

      it "ignores non-free entries in the xref stream that point to offset 0" do
        expect(subject.size).to eql(6)
        expect(subject.xref.keys).not_to include(7)
      end
    end

    context "with free_object_1_in_xref.pdf" do
      let!(:file) { File.new(pdf_spec_file("free_object_1_in_xref")) }
      subject { PDF::Reader::XRef.new(file) }

      it "loads all xrefs correctly when object 1 is a free entry" do
        # 5 entries in the xref table, 2 are free (objects 0 and 1), 3 are in-use
        expect(subject.xref.keys.size).to eql(3)
      end

      it "maps object IDs to the correct offsets" do
        # Object 2 (Catalog) should NOT be mapped to object 1
        expect(subject.xref).to have_key(2)
        expect(subject.xref).to have_key(3)
        expect(subject.xref).to have_key(4)
        expect(subject.xref).not_to have_key(1)
      end
    end

    context "with junk_prefix.pdf" do
      it "loads all xrefs correctly from a File" do
        File.open(pdf_spec_file("junk_prefix")) do |file|
          tbl      = PDF::Reader::XRef.new(file)
          # 1 xref table with 6 items (ignore the first)
          expect(tbl.xref.keys.size).to eql(6)
        end
      end

      it "loads all xrefs with an offset to skip junk at the beginning of the file" do
        File.open(pdf_spec_file("junk_prefix")) do |file|
          tbl      = PDF::Reader::XRef.new(file)
          expect(tbl.xref[1][0]).to eq(36)
          expect(tbl.xref[2][0]).to eq(130)
        end
      end
    end
  end

    context "with a file that has an incorrect value in Index" do
      let!(:file) { File.new(pdf_spec_file("cross_ref_stream"))}
      subject     { PDF::Reader::XRef.new(file)}

      it "stops at the end of the data when /Index claims more entries than it has" do
        entries = [1, 9, 0, 1, 58, 0].pack("C*")
        stream = PDF::Reader::Stream.new(
          {:Type => :XRef, :W => [1, 1, 1], :Index => [1000, 1_000_000_000_000]}, entries
        )
        subject.send(:load_xref_stream, stream)

        expect(subject.xref[1000][0]).to eql(9)
        expect(subject.xref[1001][0]).to eql(58)
        expect(subject.xref.keys).not_to include(1002)
      end

      it "stops when entries have no width" do
        stream = PDF::Reader::Stream.new(
          {:Type => :XRef, :W => [0, 0, 0], :Size => 1_000_000_000_000}, "abc"
        )
        expect {
          subject.send(:load_xref_stream, stream)
        }.not_to change { subject.xref.keys.size }
      end
    end

  context "with an xref stream whose /W array omits the type field" do
    let(:data) { StringIO.new(File.binread(pdf_spec_file("cross_ref_stream"))) }
    subject    { PDF::Reader::XRef.new(data) }

    it "defaults the type field to 1 and generation to 0 when /W is [0, 2, 0]" do
      entries = [0, 15, 64].pack("n*")
      stream = PDF::Reader::Stream.new(
        {:Type => :XRef, :W => [0, 2, 0], :Index => [1000, 3]}, entries
      )
      subject.send(:load_xref_stream, stream)

      expect(subject.xref).not_to have_key(1000)
      expect(subject.xref[1001][0]).to eql(15)
      expect(subject.xref[1002][0]).to eql(64)
    end

    it "defaults the type field to 1 and reads explicit generation when /W is [0, 2, 1]" do
      entries = [120, 2, 240, 0].pack("nCnC")
      stream = PDF::Reader::Stream.new(
        {:Type => :XRef, :W => [0, 2, 1], :Index => [1000, 2]}, entries
      )
      subject.send(:load_xref_stream, stream)

      expect(subject.xref[1000][2]).to eql(120)
      expect(subject.xref[1001][0]).to eql(240)
    end

    it "loads all objects from xref_stream_default_type.pdf" do
      File.open(pdf_spec_file("xref_stream_default_type")) do |pdf|
        tbl = PDF::Reader::XRef.new(pdf)
        expect(tbl.xref.keys.sort).to eql([1, 2, 3, 4, 5, 6])
        expect(tbl.xref[1][0]).to eql(15)
      end
    end
  end
end
