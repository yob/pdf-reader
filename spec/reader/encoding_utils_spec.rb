# typed: false
# coding: utf-8

describe PDF::Reader::EncodingUtils do
  describe ".obj_to_utf8" do
    context "with a plain ASCII string" do
      it "returns the string encoded as UTF-8" do
        result = PDF::Reader::EncodingUtils.obj_to_utf8("hello")
        expect(result).to eql("hello")
        expect(result.encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with a UTF-16 encoded string (BOM present)" do
      it "converts the string to UTF-8" do
        utf16 = "\xFE\xFF\x00W\x00o\x00r\x00d"
        result = PDF::Reader::EncodingUtils.obj_to_utf8(utf16)
        expect(result).to eql("Word")
        expect(result.encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with a Hash" do
      it "recursively converts string values to UTF-8" do
        input = { Creator: "Writer", Producer: "OpenOffice" }
        result = PDF::Reader::EncodingUtils.obj_to_utf8(input)
        expect(result[:Creator].encoding).to eql(Encoding::UTF_8)
        expect(result[:Producer].encoding).to eql(Encoding::UTF_8)
      end

      it "converts UTF-16 string values in a hash" do
        utf16 = "\xFE\xFF\x00W\x00o\x00r\x00d"
        result = PDF::Reader::EncodingUtils.obj_to_utf8({ Title: utf16 })
        expect(result[:Title]).to eql("Word")
        expect(result[:Title].encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with an Array" do
      it "recursively converts string elements to UTF-8" do
        result = PDF::Reader::EncodingUtils.obj_to_utf8(["hello", "world"])
        result.each do |str|
          expect(str.encoding).to eql(Encoding::UTF_8)
        end
      end

      it "converts UTF-16 string elements in an array" do
        utf16 = "\xFE\xFF\x00H\x00i"
        result = PDF::Reader::EncodingUtils.obj_to_utf8([utf16])
        expect(result.first).to eql("Hi")
      end
    end

    context "with a non-string, non-collection value" do
      it "returns integers unchanged" do
        expect(PDF::Reader::EncodingUtils.obj_to_utf8(42)).to eql(42)
      end

      it "returns symbols unchanged" do
        expect(PDF::Reader::EncodingUtils.obj_to_utf8(:foo)).to eql(:foo)
      end

      it "returns nil unchanged" do
        expect(PDF::Reader::EncodingUtils.obj_to_utf8(nil)).to be_nil
      end
    end
  end

  describe ".string_to_utf8" do
    context "with a plain ASCII string" do
      it "returns the string encoded as UTF-8" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("hello")
        expect(result).to eql("hello")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with a UTF-16 encoded string (BOM present)" do
      it "strips the BOM and converts to UTF-8" do
        utf16 = "\xFE\xFF\x00W\x00o\x00r\x00d"
        result = PDF::Reader::EncodingUtils.string_to_utf8(utf16)
        expect(result).to eql("Word")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end

      it "handles a multi-character UTF-16 string" do
        utf16 = "\xFE\xFF\x00O\x00p\x00e\x00n\x00O\x00f\x00f\x00i\x00c\x00e"
        result = PDF::Reader::EncodingUtils.string_to_utf8(utf16)
        expect(result).to eql("OpenOffice")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end

      it "replaces invalid bytes after the BOM with U+FFFD" do
        # BOM + OpenOffice + single byte (UTF-16 requires byte pairs)
        invalid_utf16 = "\xFE\xFF\x00O\x00p\x00e\x00n\x00O\x00f\x00f\x00i\x00c\x00e\xFF"
        result = PDF::Reader::EncodingUtils.string_to_utf8(invalid_utf16)
        expect(result).to eql("OpenOffice�")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with a UTF-8 encoded string (BOM present)" do
      it "strips the BOM and returns UTF-8" do
        utf8 = "\xEF\xBB\xBFCaf\xC3\xA9 \xE2\x80\x93 \xE6\x9D\xB1\xE4\xBA\xAC".b
        result = PDF::Reader::EncodingUtils.string_to_utf8(utf8)
        expect(result).to eql("Café – 東京")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end

      it "returns an empty string when there is only a BOM" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\xEF\xBB\xBF".b)
        expect(result).to eql("")
        expect(result.encoding).to eql(Encoding::UTF_8)
      end

      it "replaces invalid bytes after the BOM with U+FFFD" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\xEF\xBB\xBFCaf\xC3".b)
        expect(result).to eql("Caf\u{FFFD}")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end
    end

    context "with a string without a UTF-16 BOM" do
      it "force-encodes the string as UTF-8" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("D:20101113071546")
        expect(result).to eql("D:20101113071546")
        expect(result.valid_encoding?).to be true
        expect(result.encoding).to eql(Encoding::UTF_8)
      end

      it "converts 0x18 to U+02D8 BREVE" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\x18")
        expect(result.encoding).to eql(Encoding::UTF_8)
        expect(result.valid_encoding?).to be true
        expect(result).to eql("˘")
      end

      it "converts 0x19 to U+02C7 CARON" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\x19")
        expect(result.encoding).to eql(Encoding::UTF_8)
        expect(result.valid_encoding?).to be true
        expect(result).to eql("ˇ")
      end

      it "converts 0x1A to U+02C6 MODIFIER LETTER CIRCUMFLEX ACCENT" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\x1A")
        expect(result.encoding).to eql(Encoding::UTF_8)
        expect(result.valid_encoding?).to be true
        expect(result).to eql("ˆ")
      end

      it "converts 0xA0 to U+20AC EURO SIGN" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\xA0")
        expect(result.encoding).to eql(Encoding::UTF_8)
        expect(result.valid_encoding?).to be true
        expect(result).to eql("€")
      end

      it "converts 0xF0 to U+00F0 LATIN SMALL LETTER ETH" do
        result = PDF::Reader::EncodingUtils.string_to_utf8("\xF0")
        expect(result.encoding).to eql(Encoding::UTF_8)
        expect(result.valid_encoding?).to be true
        expect(result).to eql("ð")
      end
    end
  end

  describe ".string_to_pdfdoc" do
    it "converts a UTF-8 string to PDFDocEncoding" do
      result = PDF::Reader::EncodingUtils.string_to_pdfdoc("aä€")
      expect(result).to eql("a\xE4\xA0".b)
    end

    it "returns the bytes of a string with a character that isn't in PDFDocEncoding" do
      result = PDF::Reader::EncodingUtils.string_to_pdfdoc("äя")
      expect(result).to eql("äя".b)
    end

    it "returns the bytes of a string that isn't valid UTF-8" do
      result = PDF::Reader::EncodingUtils.string_to_pdfdoc("a\xE4")
      expect(result).to eql("a\xE4".b)
    end

    it "returns a binary string untouched" do
      result = PDF::Reader::EncodingUtils.string_to_pdfdoc("a\x80\xA0\xE4".b)
      expect(result).to eql("a\x80\xA0\xE4".b)
    end

    context "with strip_unmappable: true" do
      it "removes the characters that aren't in PDFDocEncoding" do
        result = PDF::Reader::EncodingUtils.string_to_pdfdoc("äя€ж", strip_unmappable: true)
        expect(result).to eql("\xE4\xA0".b)
      end

      it "returns an empty string when no character is in PDFDocEncoding" do
        result = PDF::Reader::EncodingUtils.string_to_pdfdoc("яж", strip_unmappable: true)
        expect(result).to eql("".b)
      end

      it "returns the bytes of a string that isn't valid UTF-8" do
        result = PDF::Reader::EncodingUtils.string_to_pdfdoc("a\xE4", strip_unmappable: true)
        expect(result).to eql("a\xE4".b)
      end
    end

    [
      "apples",
      "aä€",
      "äя",
      "яж",
      "a\xE4",
      "a\x80\xE4".b,
      "",
    ].each do |input|
      [false, true].each do |strip|
        it "returns a binary string for #{input.inspect} with strip_unmappable: #{strip}" do
          result = PDF::Reader::EncodingUtils.string_to_pdfdoc(input, strip_unmappable: strip)
          expect(result.encoding).to eql(Encoding::BINARY)
        end
      end
    end
  end
end
