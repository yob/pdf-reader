# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  module WidthCalculator
    # Type0 (or Composite) fonts are a "root font" that rely on a "descendant font"
    # to do the heavy lifting. The "descendant font" is a CID-Keyed font.
    # see Section 9.7.1, PDF 32000-1:2008, pp 267
    # so if we are calculating a Type0 font width, we just pass off to
    # the descendant font
    class TypeZero

      #: (PDF::Reader::Font) -> void
      def initialize(font)
        @font = font
      end

      #: (Integer?) -> Numeric
      def glyph_width(code)
        return 0 if code.nil? || code < 0

        if descendant_font = @font.descendantfonts.first
          descendant_font.glyph_width(cid_for(code)).to_f
        else
          0
        end
      end

      private

      # PDF 32000-1:2008 section 9.7.6.2: the Type0 font's CMap maps each character code to a
      # CID, which picks the glyph and its width in the descendant CIDFont. Identity-H and
      # Identity-V map each code to the same CID. We don't read any other CMap yet, so they
      # get the same treatment, which gives the wrong widths for them (#735)
      #: (Integer) -> Integer
      def cid_for(code)
        code
      end
    end
  end
end
