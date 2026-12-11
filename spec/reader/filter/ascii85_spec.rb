# typed: false
# coding: utf-8

describe PDF::Reader::Filter::Ascii85 do
  describe "#filter" do
    it "filters a ASCII85 stream correctly" do
      filter = PDF::Reader::Filter::Ascii85.new
      encoded_data = Ascii85::encode("Ruby")
      expect(filter.filter(encoded_data)).to eql("Ruby")
    end

    it "filters a ASCII85 stream missing <~ correctly" do
      filter = PDF::Reader::Filter::Ascii85.new
      encoded_data = Ascii85::encode("Ruby")[2,100]
      expect(filter.filter(encoded_data)).to eql("Ruby")
    end

    context "with output past the limit" do
      before { stub_const("PDF::Reader::Filter::MAX_OUTPUT_BYTES", 100) }

      it "decodes a stream under the limit" do
        filter = PDF::Reader::Filter::Ascii85.new
        expect(filter.filter("<~#{"z" * 20}~>")).to eql("\0" * 80)
      end

      it "raises MalformedPDFError for a stream over the limit" do
        filter = PDF::Reader::Filter::Ascii85.new
        expect {
          filter.filter("<~#{"z" * 30}~>")
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end
end
