# typed: false
# coding: utf-8

describe PDF::Reader::LZW do
  describe "#decode" do
    it "decodes a lzw compress string" do
      content = %w{ 80 0B 60 50 22 0C 0C 85 01 }.map { |byte|
        byte.to_i(16)
      }.pack("C*")

      expect(PDF::Reader::LZW.decode(content)).to eq('-----A---B')
    end

    it "decodes another lzw compressed string" do
      content = File.binread(File.dirname(__FILE__) + "/../data/lzw_compressed2.dat")

      expect(PDF::Reader::LZW.decode(content)).to match(/\ABT/)
    end

    it "raises PDF::Reader::MalformedPDFError when the stream isn't valid lzw" do
      content = File.binread(File.dirname(__FILE__) + "/../data/lzw_compressed_corrupt.dat")

      expect {
        PDF::Reader::LZW.decode(content)
      }.to raise_error(PDF::Reader::MalformedPDFError)
    end
  end

  describe PDF::Reader::LZW::StringTable do
    it "stops storing entries once every 12 bit code is used" do
      table = PDF::Reader::LZW::StringTable.new
      (258..5000).each { |code| table.add("entry #{code}") }

      expect(table.string_table_pos).to eq(4096)
      expect(table[4095]).to eq("entry 4095")
      expect(table[4096]).to be_nil
    end
  end
end
