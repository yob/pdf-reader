# typed: false
# coding: utf-8

describe PDF::Reader::Filter::Lzw do
  describe "#filter" do
    it "filters a lzw stream with no predictors correctly" do
      filter = PDF::Reader::Filter::Lzw.new
      compressed_data   = File.binread(File.dirname(__FILE__) + "/../../data/lzw_compressed.dat")
      decompressed_data = File.binread(File.dirname(__FILE__) + "/../../data/lzw_decompressed.dat")
      expect(filter.filter(compressed_data)).to eql(decompressed_data)
    end

    it "raises MalformedPDFError when the output passes the limit" do
      compressed_data   = File.binread(File.dirname(__FILE__) + "/../../data/lzw_compressed.dat")
      decompressed_data = File.binread(File.dirname(__FILE__) + "/../../data/lzw_decompressed.dat")
      at_limit   = PDF::Reader::Filter::Lzw.new({}, decompressed_data.bytesize)
      over_limit = PDF::Reader::Filter::Lzw.new({}, decompressed_data.bytesize - 1)

      expect(at_limit.filter(compressed_data)).to eql(decompressed_data)
      expect { over_limit.filter(compressed_data) }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end
end
