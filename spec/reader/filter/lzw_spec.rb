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

    it "increases the code size as late as possible when EarlyChange is 0" do
      # The code after "a" (97) is "aa" (258), then "aaa" (259) and so on
      codes = [256, 97, *(258..2100)]
      bits = codes.map { |code| code.to_s(2).rjust(9, "0") }
      bits << 257.to_s(2).rjust(12, "0")
      compressed_data = [bits.join].pack("B*")

      filter = PDF::Reader::Filter::Lzw.new(:EarlyChange => 0)
      expect(filter.filter(compressed_data)).to eql("a" * (1..1844).inject(:+))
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
