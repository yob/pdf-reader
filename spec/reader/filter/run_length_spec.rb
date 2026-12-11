# typed: false
# coding: utf-8

describe PDF::Reader::Filter::RunLength do
  describe "#filter" do
    it "filters a RunLengthDecode stream correctly" do
      filter = PDF::Reader::Filter::RunLength.new
      encoded_data = [2, "\x00"*3, 255, "\x01", 128].pack('Ca*Ca*C')
      expect(filter.filter(encoded_data)).to eql("\x00\x00\x00\x01\x01")
    end

    context "with output past the limit" do
      before { stub_const("PDF::Reader::Filter::MAX_OUTPUT_BYTES", 5) }

      it "decodes a stream at the limit" do
        filter = PDF::Reader::Filter::RunLength.new
        encoded_data = [254, "\x01", 255, "\x02", 128].pack('Ca*Ca*C')
        expect(filter.filter(encoded_data)).to eql("\x01\x01\x01\x02\x02")
      end

      it "raises MalformedPDFError for a stream over the limit" do
        filter = PDF::Reader::Filter::RunLength.new
        expect {
          filter.filter([254, "\x01", 254, "\x02", 128].pack('Ca*Ca*C'))
        }.to raise_error(PDF::Reader::MalformedPDFError)
      end
    end
  end
end
