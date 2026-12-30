# coding: utf-8
# typed: strict
# frozen_string_literal: true

################################################################################
#
# Copyright (C) 2008 James Healy (jimmy@deefa.com)
#
# Permission is hereby granted, free of charge, to any person obtaining
# a copy of this software and associated documentation files (the
# "Software"), to deal in the Software without restriction, including
# without limitation the rights to use, copy, modify, merge, publish,
# distribute, sublicense, and/or sell copies of the Software, and to
# permit persons to whom the Software is furnished to do so, subject to
# the following conditions:
#
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
# MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
# LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
# OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
# WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
#
################################################################################

class PDF::Reader

  # Builds the predefined CMaps a Type0 font can name as its Encoding (PDF 32000-1:2008 section
  # 9.7.5.2). Ideally every one of these would support the three main use cases of CMaps:
  #
  # 1. defining the valid character codes
  # 2. mapping all character codes to CIDs
  # 3. mapping all character codes to Unicode codepoints
  #
  # We don't ship Adobe's code to CID mappings yet, which means:
  #
  # 1. every CMap describes valid character codes
  # 2. most CMaps do not have CID mapping, other than `Identity-H`/`Identity-V` (because by
  #    definition in these CMaps the character code matches the CID)
  # 3. most CMaps supported by this class have Unicode mappings, because we use them as part of
  #    text extraction algorithms. We skip them for `Identity-H`/`Identity-V` when the collection
  #    is an Adobe CJK one, because we can't know the correct mapping without Adobe tables
  #
  class PredefinedCMap # :nodoc:

    # The predefined Unicode CMaps (like UniJIS-UCS2-H or UniGB-UTF16-V), use UTF-16BE codes so
    # the codes are two bytes and they map to the same Unicode codepoints
    UNICODE_NAME = /\AUni[A-Za-z0-9]+-(UCS2|UTF16)(-HW)?-[HV]\z/ #: Regexp

    # Predefined CMaps with character codes we can conver to Unicode using Ruby's built-in Encoding
    # support. Technically to turn these into Unicode we're supposed to go character code -> CID
    # -> Unicode, but doing that needs Adobe's CID tables and for now we don't *need* CIDs. This
    # is a useful compromise to enable text extraction.
    #
    # Each has the Ruby encoding and the codespace ranges from Adobe's CMap
    # file in hex, and we use these to construct a usable CMap instance
    ENCODINGS = {
      "90ms-RKSJ"  => ["Windows-31J", [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}]],
      "90msp-RKSJ" => ["Windows-31J", [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}]],
      "EUC"        => ["EUC-JP", [%w{00 80}, %w{8EA0 8EDF}, %w{A1A1 FEFE}]],
      "GB-EUC"     => ["GB2312", [%w{00 80}, %w{A1A1 FEFE}]],
      "GBK-EUC"    => ["GBK", [%w{00 80}, %w{8140 FEFE}]],
      "GBK2K"      => ["GB18030", [%w{00 7F}, %w{81308130 FE39FE39}, %w{8140 FEFE}]],
      "ETen-B5"    => ["CP950", [%w{00 80}, %w{A140 FEFE}]],
      "ETenms-B5"  => ["CP950", [%w{00 80}, %w{A140 FEFE}]],
      "HKscs-B5"   => ["Big5-HKSCS", [%w{00 80}, %w{8740 FEFE}]],
      "KSC-EUC"    => ["EUC-KR", [%w{00 80}, %w{A1A1 FEFE}]],
      "KSCms-UHC"  => ["CP949", [%w{00 80}, %w{8141 FEFE}]],
      # HW only changes which CIDs the 1 byte codes use, not the codes or their characters
      "KSCms-UHC-HW" => ["CP949", [%w{00 80}, %w{8141 FEFE}]],
    } #: Hash[String, [String, Array[[String, String]]]]

    # The other predefined CMaps in PDF 32000-1:2008 table 118, which Ruby has no encoding for.
    # We can split their strings into codes, but can't map the codes to CIDs or Unicode, so each
    # code extracts as one box.
    #
    # Each has the codespace ranges from Adobe's CMap file in hex
    CODESPACES = {
      "GBpc-EUC"  => [%w{00 80}, %w{A1A1 FCFE}, %w{FD FF}],
      "GBKp-EUC"  => [%w{00 80}, %w{8140 FEFE}],
      "B5pc"      => [%w{00 80}, %w{A140 FCFE}, %w{FD FF}],
      "CNS-EUC"   => [
        %w{00 80}, %w{8EA1A1A1 8EA1FEFE}, %w{8EA2A1A1 8EA2FEFE}, %w{8EA3A1A1 8EA3FEFE},
        %w{A1A1 FEFE},
      ],
      "83pv-RKSJ" => [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}, %w{FD FF}],
      "90pv-RKSJ" => [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}, %w{FD FF}],
      "Add-RKSJ"  => [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}],
      "Ext-RKSJ"  => [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}],
      "KSCpc-EUC" => [%w{00 84}, %w{A141 FDFE}, %w{FE FF}],
    } #: Hash[String, Array[[String, String]]]

    # Adobe's CJK character collections. CID keyed Type0 fonts have a CIDSystemInfo entry
    # that identifies the CID table to use. In the future we'll need these to lookup CIDs for
    # predefined CMaps but for now we only use them to ensure we don't tell lies and build
    # Identity-H/Identity-V predefined CMaps for CJK text that claim to convert to Unicode.
    CJK_COLLECTIONS = %w{Adobe-Japan1 Adobe-GB1 Adobe-CNS1 Adobe-Korea1} #: Array[String]

    # Transcoding every code in a CMap from ENCODINGS takes a noticeable fraction of a second,
    # so each one is built once per process. They're finished, so they can't be changed.
    @cached = {} #: Hash[String, PDF::Reader::CMap]

    # Create the predefined CMap for a particular name.
    #
    # A nil name is supported so a Type0 font with no Encoding gets Identity's code to CID mapping,
    # without decoding codes as Unicode.
    #
    # collection is the font's character collection, like "Adobe-Japan1".
    #
    # Returns nil when name isn't a predefined CMap.
    #
    #: (Symbol | nil, ?String?) -> PDF::Reader::CMap?
    def self.for(name, collection = nil)
      base = name.to_s.sub(/-[HV]\z/, "")
      if (encoded = ENCODINGS[base])
        @cached[base] ||= transcoded(encoded[0], encoded[1])
      elsif name == :H || name == :V
        # The plain JIS X 0208 CMaps use EUC-JP codes with the high bit of each byte cleared
        @cached["H"] ||= transcoded("EUC-JP", [%w{2121 7E7E}], 0x80)
      elsif name == :"Identity-H" || name == :"Identity-V"
        # Identity-H and Identity-V codes are CIDs, but unless they're in a CJK collection, where
        # they're clearly not codepoints and decode to boxes, we've always read them as codepoints
        two_byte(cids: true, unicode: !CJK_COLLECTIONS.include?(collection))
      elsif name.nil?
        two_byte(cids: true, unicode: false)
      elsif name.to_s =~ UNICODE_NAME
        two_byte(cids: false, unicode: true)
      elsif (codespaces = CODESPACES[base])
        unpack_only(codespaces)
      else
        # Not a predefined CMap, so we don't know its codes
        nil
      end
    end

    # Constructs a CMap that can split strings into codes using the codespace ranges, but can't
    # map them to CIDs or Unicode
    #
    #: (Array[[String, String]]) -> PDF::Reader::CMap
    def self.unpack_only(codespaces)
      cmap = CMap.new
      codespaces.each do |first, last|
        cmap.add_codespace([first].pack("H*"), [last].pack("H*"))
      end
      cmap.finish
    end
    private_class_method :unpack_only

    # Constructs a CMap with every two byte code as its codespace. With cids, each code maps to
    # the CID with the same value, and with unicode, to the codepoint with the same value.
    #
    #: (cids: bool, unicode: bool) -> PDF::Reader::CMap
    def self.two_byte(cids:, unicode:)
      cmap = CMap.new
      cmap.add_codespace("\x00\x00".b, "\xFF\xFF".b)
      cmap.add_cidrange(0x0000, 0xFFFF, 0) if cids
      cmap.add_bfrange(0x0000, 0xFFFF, [0]) if unicode
      cmap.finish
    end
    private_class_method :two_byte

    # Constructs a CMap that can decode every code in the codespace ranges that the named Ruby
    # encoding supports. The generated CMap cannot map character codes to CIDs.
    #
    # The exception is named CMaps that use 4 byte codes, like GBK2K. That's too many to
    # store in memory so for these the CMap will know how to split a string but won't be
    # able to map codes >2 bytes into Unicode.
    #
    # offset is optional, but when provided it is added to each byte in the hex string before it's
    # mapped to a Unicode codepoint
    #
    #: (String, Array[[String, String]], ?Integer) -> PDF::Reader::CMap
    def self.transcoded(encoding, codespaces, offset = 0)
      cmap = CMap.new
      codespaces.each do |first, last|
        cmap.add_codespace([first].pack("H*"), [last].pack("H*"))
        next if first.size > 4

        codes_in_range(first, last).each do |code|
          codepoints = transcode(code, encoding, offset)
          cmap.add_bfchar(code.hex, codepoints) if codepoints
        end
      end
      cmap.finish
    end
    private_class_method :transcoded

    # Given a string with hex bytes and a ruby encoding name (like EUC-JP), returns the Unicode
    # codepoints the string maps to. Optionally adds offset to each byte in the hex string before
    # mapping to Unicode.
    #
    # Returns nil if the named encoding doesn't define the character code
    #
    # Example, using 0x2A in EUC-JP, which translates to "*" (also 0x2A) in Unicode.
    #
    #     PDF::Reader::PredefinedCMap.send(:transcode, "2A2A", "EUC-JP")
    #     [42,42]
    #
    #     PDF::Reader::PredefinedCMap.send(:transcode, "2A2A", "EUC-JP", 2)
    #     [44,44]
    #
    # Or 0x8FA2ED in EUC-JP, which translates to "©" (0xA9) in Unicode
    #
    #     PDF::Reader::PredefinedCMap.send(:transcode, "8fa2ed", "EUC-JP")
    #     [169]
    #
    #     PDF::Reader::PredefinedCMap.send(:transcode, "8fa2ed", "EUC-JP").pack("U*")
    #     ©
    #
    #: (String, String, ?Integer) -> Array[Integer]?
    def self.transcode(code, encoding, offset = 0)
      bytes = [code].pack("H*").bytes.map { |byte| byte + offset }.pack("C*")
      bytes.force_encoding(encoding).encode("UTF-8").codepoints
    rescue EncodingError
      nil
    end
    private_class_method :transcode

    # Every code in a codespace range, in hex. The inputs are assumed to be a string describing
    # bytes in hex, because that's what CMaps use to describe a range.
    #
    # For simple inputs of a single byte (two nibbles), the output is every byte sequentially
    # between them (inclusive):
    #
    #     PDF::Reader::PredefinedCMap.send(:codes_in_range, "01", "04")
    #     ["01", "02", "03", "04"]
    #
    #     PDF::Reader::PredefinedCMap.send(:codes_in_range, "A5", "A9")
    #     ["A5", "A6", "A7", "A8", "A9"]
    #
    # However if the inputs are two bytes (four nibbles) then the output is the range between the
    # first bytes combined with the range between the second bytes.
    #
    #     PDF::Reader::PredefinedCMap.send(:codes_in_range, "01A1", "02A2")
    #     ["01A1", "01A2", "02A1", "02A2"]
    #
    #: (String, String) -> Array[String]
    def self.codes_in_range(first, last)
      highs = [last].pack("H*").bytes
      [first].pack("H*").bytes.each_with_index.inject([""]) { |codes, (low, i)|
        bytes = (low..highs.fetch(i)).map { |byte| format("%02X", byte) }
        codes.flat_map { |code| bytes.map { |byte| code + byte } }
      }
    end
    private_class_method :codes_in_range
  end
end
