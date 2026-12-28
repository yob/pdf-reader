# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  module WidthCalculator
    # CIDFontType0 or CIDFontType2 use DW (integer) and W (array) to determine
    # glyph widths, note that CIDFontType2 will contain a true type font
    # program which could be used to calculate width, however, a conforming writer
    # is supposed to convert the widths for the CIDs used into the W array
    # so that it can be used.
    # see Section 9.7.4.1, PDF 32000-1:2008, pp 269-270
    class Composite

      #: (PDF::Reader::Font) -> void
      def initialize(font)
        @font = font
        @widths = PDF::Reader::CidWidths.new(
          @font.cid_default_width, @font.cid_widths
        ) #: PDF::Reader::CidWidths
      end

      #: (Integer?) -> Numeric
      def glyph_width(code)
        return 0 if code.nil? || code < 0

        # W is keyed by CID. We use the character code as the CID, which is only right for
        # Identity-H and Identity-V fonts (#735)
        @widths[code].to_f
      end
    end
  end
end
