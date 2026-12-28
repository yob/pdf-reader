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

    it "decodes a string that ends without an EOD code" do
      # the codes 256 45 258 258 65 259 66, and then 1 bit of padding
      content = %w{ 80 0B 60 50 22 0C 0C 84 }.map { |byte|
        byte.to_i(16)
      }.pack("C*")

      expect(PDF::Reader::LZW.decode(content)).to eq('-----A---B')
    end

    it "decodes a string that is cut off in the middle of a code" do
      content = %w{ 80 0B 60 50 22 0C 0C }.map { |byte|
        byte.to_i(16)
      }.pack("C*")

      expect(PDF::Reader::LZW.decode(content)).to eq('-----A---')
    end

    it "decodes a string with repeated clear table codes" do
      codes = [256, 256, 65, 66, 256, 256, 67, 257]
      content = [codes.map { |code| code.to_s(2).rjust(9, "0") }.join].pack("B*")

      expect(PDF::Reader::LZW.decode(content)).to eq('ABC')
    end

    it "decodes a string that doesn't start with a clear table code" do
      codes = [65, 66, 258, 257]
      content = [codes.map { |code| code.to_s(2).rjust(9, "0") }.join].pack("B*")

      expect(PDF::Reader::LZW.decode(content)).to eq('ABAB')
    end

    it "decodes empty data to an empty string" do
      expect(PDF::Reader::LZW.decode("".dup)).to eq('')
    end

    it "raises PDF::Reader::MalformedPDFError when the first code isn't in the table" do
      codes = [256, 300, 257]
      content = [codes.map { |code| code.to_s(2).rjust(9, "0") }.join].pack("B*")

      expect {
        PDF::Reader::LZW.decode(content)
      }.to raise_error(PDF::Reader::MalformedPDFError)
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
