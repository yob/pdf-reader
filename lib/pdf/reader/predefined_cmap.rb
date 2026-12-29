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

  # Builds the predefined CMaps a Type0 font can name as its Encoding (PDF 32000-1:2008
  # section 9.7.5.2). We don't ship Adobe's code to CID mappings yet, so only Identity-H and
  # Identity-V map codes to CIDs, and only the Unicode CMaps and the ones in ENCODINGS say
  # which character each code draws. The rest read 2 byte codes and decode nothing (#735)
  #
  class PredefinedCMap # :nodoc:

    # The predefined Unicode CMaps, like UniJIS-UCS2-H or UniGB-UTF16-V, use UTF-16BE codes, so
    # each 2 byte code is the character it draws
    UNICODE_NAME = /\AUni[A-Za-z0-9]+-(UCS2|UTF16)(-HW)?-[HV]\z/ #: Regexp

    # Predefined CMaps whose codes are a legacy encoding that Ruby can transcode, keyed by name
    # without -H or -V. Each has the Ruby encoding and the codespace ranges from Adobe's CMap
    # file, in hex, and we decode every code in those ranges by transcoding it. This is good
    # enough for now, but one day we may vendor Adobe's predefined CMaps instead.
    ENCODINGS = {
      "90ms-RKSJ" => ["Windows-31J", [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}]],
      "90msp-RKSJ" => ["Windows-31J", [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}]],
      "EUC" => ["EUC-JP", [%w{00 80}, %w{8EA0 8EDF}, %w{A1A1 FEFE}]],
      "GB-EUC" => ["GB2312", [%w{00 80}, %w{A1A1 FEFE}]],
      "GBK-EUC" => ["GBK", [%w{00 80}, %w{8140 FEFE}]],
      "GBK2K" => ["GB18030", [%w{00 7F}, %w{81308130 FE39FE39}, %w{8140 FEFE}]],
      "ETen-B5" => ["CP950", [%w{00 80}, %w{A140 FEFE}]],
      "ETenms-B5" => ["CP950", [%w{00 80}, %w{A140 FEFE}]],
      "HKscs-B5" => ["Big5-HKSCS", [%w{00 80}, %w{8740 FEFE}]],
      "KSC-EUC" => ["EUC-KR", [%w{00 80}, %w{A1A1 FEFE}]],
      "KSCms-UHC" => ["CP949", [%w{00 80}, %w{8141 FEFE}]],
    } #: Hash[String, [String, Array[[String, String]]]]

    # Adobe's CJK character collections. Identity-H and Identity-V codes in a font that uses
    # one are CIDs in it, which we can't map to Unicode without vendoring Adobe's data.
    CJK_COLLECTIONS = %w{Adobe-Japan1 Adobe-GB1 Adobe-CNS1 Adobe-Korea1} #: Array[String]

    # Transcoding every code in a CMap from ENCODINGS takes a noticeable fraction of a second,
    # so each one is built once per process. They're finished, so they can't be changed.
    @transcoded = {} #: Hash[String, PDF::Reader::CMap]

    # The predefined CMap with this name. A Type0 font with no Encoding gets Identity's code
    # to CID mapping, without decoding codes as Unicode. collection is the font's character
    # collection, like "Adobe-Japan1".
    #
    #: (Symbol | nil, ?String?) -> PDF::Reader::CMap
    def self.for(name, collection = nil)
      base = name.to_s.sub(/-[HV]\z/, "")
      if (encoded = ENCODINGS[base])
        return @transcoded[base] ||= transcoded(encoded[0], encoded[1])
      elsif name == :H || name == :V
        # The plain JIS X 0208 CMaps use EUC-JP codes with the high bit of each byte cleared
        return @transcoded["H"] ||= transcoded("EUC-JP", [%w{2121 7E7E}], 0x80)
      end

      identity = name == :"Identity-H" || name == :"Identity-V"
      cmap = CMap.new
      cmap.add_codespace("\x00\x00".b, "\xFF\xFF".b)
      cmap.add_cidrange(0x0000, 0xFFFF, 0) if name.nil? || identity
      # Identity-H and Identity-V codes are CIDs, but unless they're in a CJK collection, where
      # they're clearly not codepoints and decode to boxes, we've always read them as codepoints
      if (identity && !CJK_COLLECTIONS.include?(collection)) || name.to_s =~ UNICODE_NAME
        cmap.add_bfrange(0x0000, 0xFFFF, [0])
      end
      cmap.finish
    end

    # A CMap that decodes every code in the codespace ranges that the Ruby encoding can
    # transcode. GBK2K's 4 byte range has over a million codes, too many to transcode up front,
    # so codes in ranges longer than 2 bytes split correctly but decode to nothing. offset is
    # added to each byte of a code before transcoding it.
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

    # The codepoints for a code in hex, after adding offset to each byte, or nil when the
    # encoding doesn't define it
    #
    #: (String, String, Integer) -> Array[Integer]?
    def self.transcode(code, encoding, offset)
      bytes = [code].pack("H*").bytes.map { |byte| byte + offset }.pack("C*")
      bytes.force_encoding(encoding).encode("UTF-8").codepoints
    rescue EncodingError
      nil
    end
    private_class_method :transcode

    # Every code in a codespace range, in hex. Each byte varies separately, so <8140> <9FFC>
    # covers 0x81 to 0x9F followed by 0x40 to 0xFC.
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
