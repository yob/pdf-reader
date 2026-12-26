# typed: false
# coding: utf-8

require "delegate"
require "pathname"

describe PDF::Reader::ObjectHash do
  describe "mixins" do
    it "has enumerable mixed in" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.map { |ref, obj| obj.class }.size).to eql(57)
    end
  end

  describe "initialisation" do
    it "correctly loads a PDF from a StringIO object" do
      filename = pdf_spec_file("cairo-unicode")
      io = StringIO.new(File.binread(filename))
      h = PDF::Reader::ObjectHash.new(io)

      expect(h.map { |ref, obj| obj.class }.size).to eql(57)
    end

    it "correctly loads a PDF from a string containing a file path" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.map { |ref, obj| obj.class }.size).to eql(57)
    end

    # This means PDF::Reader.open(URI.open("https://example.com/foo.pdf")) will work
    it "correctly loads a PDF via a Tempfile object" do
      filename = pdf_spec_file("cairo-unicode")

      Tempfile.open('foo.pdf') do |tempfile|
        tempfile.write File.binread(filename)
        tempfile.rewind
        h = PDF::Reader::ObjectHash.new(tempfile)

        expect(h.map { |ref, obj| obj.class }.size).to eql(57)
      end
    end

    # Wrappers that delegate to an IO (chunked-download objects, decorators)
    # quack like an IO without inheriting from it
    it "correctly loads a PDF via an IO-like object that delegates read and seek" do
      filename = pdf_spec_file("cairo-unicode")

      File.open(filename, "rb") do |file|
        h = PDF::Reader::ObjectHash.new(SimpleDelegator.new(file))

        expect(h.map { |ref, obj| obj.class }.size).to eql(57)
      end
    end

    # A Pathname responds to read, but reading it in text mode can transcode the PDF
    it "correctly loads a PDF from a Pathname when the default encodings aren't binary" do
      external, internal = Encoding.default_external, Encoding.default_internal
      begin
        Encoding.default_external = Encoding::ISO_8859_1
        Encoding.default_internal = Encoding::UTF_8

        h = PDF::Reader::ObjectHash.new(Pathname.new(pdf_spec_file("cairo-unicode")))

        expect(h.map { |ref, obj| obj.class }.size).to eql(57)
      ensure
        Encoding.default_external = external
        Encoding.default_internal = internal
      end
    end

    # Like a zip entry stream or a chunked download, which lack some IO methods (#501, #520)
    it "correctly loads a PDF via an IO-like object that only responds to read" do
      data = File.binread(pdf_spec_file("cairo-unicode"))
      stream = Object.new
      stream.define_singleton_method(:read) { data }

      h = PDF::Reader::ObjectHash.new(stream)

      expect(h.map { |ref, obj| obj.class }.size).to eql(57)
    end

    it "raises an ArgumentError if passed a non filename and non IO" do
      expect {PDF::Reader::ObjectHash.new(10)}.to raise_error(ArgumentError)
    end
  end

  describe "#[]" do

    it "returns nil for any invalid hash key" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h[-1]).to be_nil
      expect(h[nil]).to be_nil
      expect(h["James"]).to be_nil
    end

    it "returns nil for any hash key that doesn't exist" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h[10000]).to be_nil
    end

    it "correctly extracts an int object using int or string keys" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h[3]).to eql(3649)
      expect(h["3"]).to eql(3649)
      expect(h["3james"]).to eql(3649)
    end

    it "correctly extracts an int object using PDF::Reference as a key" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)
      ref = PDF::Reader::Reference.new(3,0)

      expect(h[ref]).to eql(3649)
    end

    context "with cyclic or deeply nested indirect references" do
      def build_pdf(objs, trailer_extra = "")
        out = "%PDF-1.4\n".b
        positions = []
        objs.each_with_index do |body, i|
          positions << out.bytesize
          out << "#{i + 1} 0 obj\n#{body}\nendobj\n".b
        end
        xref_pos = out.bytesize
        out << "xref\n0 #{objs.size + 1}\n0000000000 65535 f \n"
        positions.each { |pos| out << format("%010d 00000 n \n", pos) }
        out << "trailer\n<< /Size #{objs.size + 1} /Root 1 0 R #{trailer_extra}>>\n"
        out << "startxref\n#{xref_pos}\n%%EOF\n"
        StringIO.new(out)
      end

      it "loads a stream whose /Length is a valid indirect reference" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 3 0 R >>\nstream\nBT ET\nendstream",
          "5",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect(h[2]).to be_a(PDF::Reader::Stream)
        expect(h[2].data).to eq("BT ET")
      end

      it "loads a stream whose /Length is stored in an object stream" do
        out = "%PDF-1.5\n".dup
        objstm_body = "3 0 5"
        objstm_pos = out.bytesize
        out << "2 0 obj\n<< /Type /ObjStm /N 1 /First 4 /Length #{objstm_body.bytesize} >>\n"
        out << "stream\n#{objstm_body}\nendstream\nendobj\n"
        stream_pos = out.bytesize
        out << "4 0 obj\n<< /Length 3 0 R >>\nstream\nBT ET\nendstream\nendobj\n"
        xref_pos = out.bytesize
        entries = [
          [0, 0, 255],
          [1, xref_pos, 0],
          [1, objstm_pos, 0],
          [2, 2, 0],
          [1, stream_pos, 0],
        ].map { |type, f2, f3| [type, f2, f3].pack("CnC") }.join
        out << "1 0 obj\n<< /Type /XRef /Size 5 /W [1 2 1] /Length #{entries.bytesize} >>\n"
        out << "stream\n#{entries}\nendstream\nendobj\n"
        out << "startxref\n#{xref_pos}\n%%EOF\n"
        h = PDF::Reader::ObjectHash.new(StringIO.new(out))

        expect(h[4]).to be_a(PDF::Reader::Stream)
        expect(h[4].data).to eq("BT ET")
      end

      # "BT ET" in rows of 5 columns, with PNG predictor "None"
      let(:predicted) { Zlib::Deflate.deflate("\x00BT ET") }

      def flate_stream(entries)
        "<< /Length #{predicted.bytesize} #{entries} >>\nstream\n".b + predicted + "\nendstream".b
      end

      it "decodes a stream whose /DecodeParms is an indirect reference" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          flate_stream("/Filter /FlateDecode /DecodeParms 3 0 R"),
          "<< /Predictor 12 /Columns 5 >>",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect(h[2].unfiltered_data).to eq("BT ET")
      end

      it "decodes a stream with indirect references in the /Filter and /DecodeParms arrays" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          flate_stream("/Filter [3 0 R] /DecodeParms [4 0 R]"),
          "/FlateDecode",
          "<< /Predictor 12 /Columns 5 >>",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect(h[2].unfiltered_data).to eq("BT ET")
      end

      it "decodes a stream with an indirect reference in the /DecodeParms dictionary" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          flate_stream("/Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 3 0 R >>"),
          "5",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect(h[2].unfiltered_data).to eq("BT ET")
      end

      it "keeps a reference to a stream in the /DecodeParms dictionary" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 5 /Filter /JBIG2Decode /DecodeParms << /JBIG2Globals 3 0 R >> >>\n" \
            "stream\nBT ET\nendstream",
          "<< /Length 5 >>\nstream\nBT ET\nendstream",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect(h[2].hash[:DecodeParms]).to eq(JBIG2Globals: PDF::Reader::Reference.new(3, 0))
      end

      it "raises MalformedPDFError when a stream's /DecodeParms references itself" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 5 /Filter /FlateDecode /DecodeParms 2 0 R >>\nstream\nBT ET\nendstream",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
      end

      it "raises MalformedPDFError when a stream's /Length references itself" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 2 0 R >>\nstream\nBT ET\nendstream",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
        expect(h[1]).to eq({ :Type => :Catalog })
      end

      it "raises MalformedPDFError when a stream's /Filter references itself" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 5 /Filter 2 0 R >>\nstream\nBT ET\nendstream",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
      end

      it "raises MalformedPDFError when two streams reference each other's /Length" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 3 0 R >>\nstream\nBT ET\nendstream",
          "<< /Length 2 0 R >>\nstream\nBT ET\nendstream",
        ])
        h = PDF::Reader::ObjectHash.new(io)

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
      end

      it "raises MalformedPDFError when an object stream entry references itself" do
        out = "%PDF-1.5\n".dup
        xref_pos = out.bytesize
        entries = [
          0, 0, 255,
          1, xref_pos, 0,
          2, 2, 0,
        ].pack("C*")
        out << "1 0 obj\n<< /Type /XRef /Size 3 /W [1 1 1] /Length #{entries.bytesize} >>\n"
        out << "stream\n#{entries}\nendstream\nendobj\n"
        out << "startxref\n#{xref_pos}\n%%EOF\n"
        h = PDF::Reader::ObjectHash.new(StringIO.new(out))

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError)
      end

      it "raises MalformedPDFError when an object stream's /Length lives inside itself" do
        out = "%PDF-1.5\n".dup
        objstm_body = "3 0 5"
        objstm_pos = out.bytesize
        out << "2 0 obj\n<< /Type /ObjStm /N 1 /First 4 /Length 3 0 R >>\n"
        out << "stream\n#{objstm_body}\nendstream\nendobj\n"
        xref_pos = out.bytesize
        entries = [
          [0, 0, 255],
          [1, xref_pos, 0],
          [1, objstm_pos, 0],
          [2, 2, 0],
        ].map { |type, f2, f3| [type, f2, f3].pack("CnC") }.join
        out << "1 0 obj\n<< /Type /XRef /Size 4 /W [1 2 1] /Length #{entries.bytesize} >>\n"
        out << "stream\n#{entries}\nendstream\nendobj\n"
        out << "startxref\n#{xref_pos}\n%%EOF\n"
        h = PDF::Reader::ObjectHash.new(StringIO.new(out))

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError)
        expect { h[3] }.to raise_error(PDF::Reader::MalformedPDFError)
      end

      it "raises MalformedPDFError for a non-cyclic chain of streams" do
        objs = ["<< /Type /Catalog >>"]
        (2..50).each do |i|
          len = (i < 50) ? "#{i + 1} 0 R" : "0"
          objs << "<< /Length #{len} >>\nstream\n\nendstream"
        end
        h = PDF::Reader::ObjectHash.new(build_pdf(objs))

        expect { h[2] }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
      end

      it "raises MalformedPDFError when trailer /Encrypt points to a self-referential stream" do
        io = build_pdf([
          "<< /Type /Catalog >>",
          "<< /Length 2 0 R >>\nstream\nBT ET\nendstream",
        ], "/Encrypt 2 0 R ")

        expect {
          PDF::Reader::ObjectHash.new(io)
        }.to raise_error(PDF::Reader::MalformedPDFError, /unexpected stream/)
      end
    end
  end

  describe "#object" do

    it "returns regular objects unchanged" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.object(-1)).to      eql(-1)
      expect(h.object(nil)).to     be_nil
      expect(h.object("James")).to eql("James")
    end

    it "translates reference objects into an extracted PDF object" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.object(PDF::Reader::Reference.new(3,0))).to eql(3649)
    end
  end

  describe "#deref_array_of_numbers" do
    let(:hash) do
      PDF::Reader::ObjectHash.new pdf_spec_file("cairo-unicode")
    end

    it "returns the referenced number when an item is a reference" do
      expect(
        hash.deref_array_of_numbers([0, PDF::Reader::Reference.new(3,0), 1.5])
      ).to eq([0, 3649, 1.5])
    end
  end

  describe "#deref!" do

    let(:hash) do
      PDF::Reader::ObjectHash.new pdf_spec_file("cairo-unicode")
    end

    it "returns regular objects unchanged" do
      expect(hash.deref!(-1)).to      eql(-1)
      expect(hash.deref!(nil)).to     be_nil
      expect(hash.deref!("James")).to eql("James")
    end

    it "translates reference objects into an extracted PDF object" do
      expect(hash.deref!(PDF::Reader::Reference.new(3,0))).to eq 3649
    end

    it "recursively dereferences references within hashes" do
      font_descriptor = hash.deref! PDF::Reader::Reference.new(17, 0)
      expect(font_descriptor[:FontFile3]).to be_an_instance_of \
        PDF::Reader::Stream
    end

    it "recursively dereferences references within stream hashes" do
      font_file = hash.deref! PDF::Reader::Reference.new(15, 0)
      expect(font_file.hash[:Length]).to eq 2103
    end

    it "recursively dereferences references within arrays" do
      font = hash.deref! PDF::Reader::Reference.new(19, 0)
      expect(font[:DescendantFonts][0][:Subtype]).to eq :CIDFontType0
    end

    it "returns a new Hash, not mutate the provided Hash" do
      orig_collection = {}
      new_collection  = hash.deref!(orig_collection)

      expect(orig_collection.object_id).not_to eq(new_collection.object_id)
    end

    it "returns a new Array, not mutate the provided Array" do
      orig_collection = []
      new_collection  = hash.deref!(orig_collection)

      expect(orig_collection.object_id).not_to eq(new_collection.object_id)
    end

    # a -> b -> c -> a
    context "with nested Array's that reference themselves" do
      let(:a) { [1, b] }
      let(:b) { [2, c] }
      let(:c) { [3] }

      before do
        c << a
      end

      it "returns a new Array, not mutate the provided Array" do
        result = hash.deref!(c)

        expect(result).to be_a(Array)
      end
    end
  end

  describe "#fetch" do

    it "raises IndexError for any invalid hash key when no default is provided" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect { h.fetch(-1) }.to raise_error(IndexError)
      expect { h.fetch(nil) }.to raise_error(IndexError)
      expect { h.fetch("James") }.to raise_error(IndexError)
    end

    it "returns default for any hash key that doesn't exist when a default is provided" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.fetch(10000, "default")).to eql("default")
    end

    it "correctly extracts an int object using int or string keys" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.fetch(3)).to eql(3649)
      expect(h.fetch("3")).to eql(3649)
      expect(h.fetch("3james")).to eql(3649)
    end

    it "correctly extracts an int object using PDF::Reader::Reference keys" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)
      ref = PDF::Reader::Reference.new(3,0)

      expect(h.fetch(ref)).to eql(3649)
    end
  end

  describe "#each" do

    it "iterates 57 times when using cairo-unicode PDF" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      count = 0
      h.each do
        count += 1
      end
      expect(count).to eql(57)
    end

    it "provides a PDF::Reader::Reference to each iteration" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      h.each do |id, obj|
        expect(id).to be_a_kind_of(PDF::Reader::Reference)
        expect(obj).not_to be_nil
      end
    end
  end

  describe "#each_key" do

    it "iterates 57 times when using cairo-unicode PDF" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      count = 0
      h.each_key do
        count += 1
      end
      expect(count).to eql(57)
    end

    it "provides a PDF::Reader::Reference to each iteration" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      h.each_key do |ref|
        expect(ref).to be_a_kind_of(PDF::Reader::Reference)
      end
    end
  end

  describe "#each_value" do

    it "iterates 57 times when using cairo-unicode PDF" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      count = 0
      h.each_value do
        count += 1
      end
      expect(count).to eql(57)
    end
  end

  describe "#size" do

    it "returns 57 when using cairo-unicode PDF" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.size).to eql(57)
    end
  end

  describe "#empty?" do

    it "returns false when using cairo-unicode PDF" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.empty?).to be_falsey
    end
  end

  describe "#has_key?" do

    it "returns true when called with a valid ID" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.has_key?(1)).to be_truthy
      expect(h.has_key?(PDF::Reader::Reference.new(1,0))).to be_truthy
    end

    it "returns false when called with an invalid ID" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.has_key?(-1)).to be_falsey
      expect(h.has_key?(nil)).to be_falsey
      expect(h.has_key?("James")).to be_falsey
      expect(h.has_key?(PDF::Reader::Reference.new(10000,0))).to be_falsey
    end
  end

  describe "#has_value?" do

    it "returns true when called with a valid object" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.has_value?(3649)).to be_truthy
    end

    it "returns false when called with an invalid object" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.has_value?(-1)).to be_falsey
      expect(h.has_value?(nil)).to be_falsey
      expect(h.has_value?("James")).to be_falsey
    end
  end

  describe "#keys" do

    it "returns an array of keys" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      keys = h.keys
      expect(keys.size).to eql(57)
      keys.each { |k| expect(k).to be_a_kind_of(PDF::Reader::Reference) }
    end
  end

  describe "#values" do

    it "returns an array of object" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      values = h.values
      expect(values.size).to eql(57)
      values.each { |v| expect(v).not_to be_nil }
    end
  end

  describe "#values_at" do

    it "returns an array of object" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)
      ref3 = PDF::Reader::Reference.new(3,0)
      ref6 = PDF::Reader::Reference.new(6,0)

      expect(h.values_at(3,6)).to eql([3649,3287])
      expect(h.values_at(ref3,ref6)).to eql([3649,3287])
    end
  end

  describe "#to_a" do

    it "returns an array of 57 arrays" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      arr = h.to_a
      expect(arr.size).to eql(57)
      arr.each { |a| expect(a).to be_a_kind_of(Array) }
    end
  end

  describe "#trailer" do

    it "returns the document trailer dictionary" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.trailer[:Size]).to eql(58)
      expect(h.trailer[:Root]).to eql(PDF::Reader::Reference.new(57,0))
      expect(h.trailer[:Info]).to eql(PDF::Reader::Reference.new(56,0))
    end
  end

  describe "#pdf_version" do

    it "returns the document PDF version dictionary" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)

      expect(h.pdf_version).to eql(1.4)
    end
  end

  describe "#page_references" do

    it "returns an Array of PDF::Reader::Reference objs" do
      filename = pdf_spec_file("cairo-unicode")
      h = PDF::Reader::ObjectHash.new(filename)
      expect(h.page_references).to be_a(Array)
      h.page_references.each do |ref|
        expect(ref).to be_a(PDF::Reader::Reference)
      end
    end

    it "raises a MalformedPDFError if dereferenced value is not a dict" do
      filename = pdf_spec_file("page_reference_is_not_a_dict")
      h = PDF::Reader::ObjectHash.new(filename)
      expect { h.page_references }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end
end
