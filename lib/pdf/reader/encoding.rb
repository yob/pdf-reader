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
  # Util class for working with string encodings in PDF files. Mostly used to
  # convert strings of various PDF-dialect encodings into UTF-8.
  class Encoding # :nodoc:
    CONTROL_CHARS = [0,1,2,3,4,5,6,7,8,11,12,14,15,16,17,18,19,20,21,22,23,
                     24,25,26,27,28,29,30,31] #: Array[Integer]
    UNKNOWN_CHAR = 0x25AF #: Integer # ▯
    DEFAULT_MAPPING = (0..255).each_with_object({}) { |i, h|
      h[i] = CONTROL_CHARS.include?(i) ? UNKNOWN_CHAR : i
    }.freeze #: Hash[Integer, Integer]

    # PDF 32000-1:2008 section 9.7.5.2: a Type0 font can name a predefined CMap like
    # 90ms-RKSJ-H or UniGB-UCS2-H as its Encoding. Their names all end in the writing mode,
    # -H or -V, which no simple font encoding name does.
    CMAP_NAME = /-[HV]\z/ #: Regexp

    # Cache mapping files to avoid re-reading and re-parsing the same file for
    # every Encoding that uses it (e.g. many fonts sharing StandardEncoding).
    FILE_MAPPINGS = {} #: Hash[String, Hash[Integer, Integer]]

    #: String
    attr_reader :unpack

    # glyphlist converts the glyph names in the Differences table to unicode. The font
    # passes one when its names need a particular list, such as the ZapfDingbats names.
    #
    #: (Hash[Symbol, untyped] | Symbol | nil, ?PDF::Reader::GlyphHash?) -> void
    def initialize(enc, glyphlist = nil)
      # maps from character codes to UTF-8 strings.
      @string_cache  = {} #: Hash[Integer, String]

      @enc_name = :StandardEncoding #: Symbol
      if enc.kind_of?(Hash)
        @enc_name = enc[:Encoding] || enc[:BaseEncoding]
      elsif enc && enc.respond_to?(:to_sym)
        @enc_name = enc.to_sym
      end

      @unpack   = get_unpack(@enc_name) #: String
      @map_file = get_mapping_file(@enc_name) #: String | nil
      @differences = nil #: Hash[Integer, Symbol] | nil
      @glyphlist = glyphlist || PDF::Reader::GlyphHash.new #: PDF::Reader::GlyphHash

      # maps from character codes to Unicode codepoints
      # If we have a mapping file, use the cached parsed version (loaded once per file)
      if @map_file
        @mapping = (
          FILE_MAPPINGS[@map_file] ||= build_file_mapping(@map_file)
        ).dup #: Hash[Integer, Integer]
      else
        @mapping = DEFAULT_MAPPING.dup
      end #: Hash[Integer, Integer]

      if enc.is_a?(Hash) && enc[:Differences]
        self.differences = enc[:Differences]
      end
    end

    # set the differences table for this encoding. should be an array in the following format:
    #
    #   [25, :A, 26, :B]
    #
    # The array alternates between a decimal byte number and a glyph name to map to that byte
    #
    # To save space the following array is also valid and equivalent to the previous one
    #
    #   [25, :A, :B]
    #: (Array[Integer | Symbol]) -> Hash[Integer, Symbol]
    def differences=(diff)
      PDF::Reader::Error.validate_type(diff, "diff", Array)

      @differences = {}
      byte = 0
      diff.each do |val|
        if val.kind_of?(Numeric)
          byte = val.to_i
        else
          codepoint = @glyphlist.name_to_unicode(val)
          if codepoint
            @differences[byte] = val
            @mapping[byte] = codepoint
          end
          byte += 1
        end
      end
      @differences
    end

    #: () -> Hash[Integer, Symbol]
    def differences
      # this method is only used by the spec tests
      @differences ||= {}
    end

    # convert the specified string to utf8
    #
    # * unpack raw bytes into codepoints
    # * replace any that have entries in the differences table with a glyph name
    # * convert codepoints from source encoding to Unicode codepoints
    # * convert any glyph names to Unicode codepoints
    # * replace characters that didn't convert to Unicode nicely with something
    #   valid
    # * pack the final array of Unicode codepoints into a utf-8 string
    # * mark the string as utf-8 if we're running on a M17N aware VM
    #
    #: (String) -> String
    def to_utf8(str)
      if utf8_conversion_impossible?
        little_boxes(str.unpack(unpack).size)
      else
        convert_to_utf8(str)
      end
    end

    #: (Integer) -> String
    def int_to_utf8_string(glyph_code)
      @string_cache[glyph_code] ||= internal_int_to_utf8_string(glyph_code)
    end

    # convert an integer glyph code into an Adobe glyph name.
    #
    #     int_to_name(65)
    #     => [:A]
    #
    #: (Integer) -> Array[Symbol]
    def int_to_name(glyph_code)
      if utf8_conversion_impossible?
        []
      elsif (name = differences[glyph_code])
        [name]
      elsif @mapping[glyph_code]
        val = @mapping[glyph_code]
        if val
          @glyphlist.unicode_to_name(val)
        else
          []
        end
      else
        []
      end
    end

    private

    # returns a hash that:
    #: (Integer) -> String
    def internal_int_to_utf8_string(glyph_code)
      # We don't ship the predefined CMaps, so without a ToUnicode we can't tell what the
      # codes mean. A box shows that, where reading them as single byte StandardEncoding
      # codes gave text that looked real (#735). Identity-H and Identity-V codes still pass
      # through as codepoints, as they always have.
      return little_boxes(1) if predefined_cmap?

      codepoint = @mapping[glyph_code.to_i] || glyph_code.to_i
      if valid_unicode_scalar?(codepoint.to_i)
        codepoints = [codepoint]
      else
        codepoints = [UNKNOWN_CHAR]
      end
      ret = codepoints.pack("U*")
      ret.force_encoding("UTF-8")
      ret
    end

    #: () -> bool
    def utf8_conversion_impossible?
      !(@enc_name.to_s =~ CMAP_NAME).nil?
    end

    #: () -> bool
    def predefined_cmap?
      utf8_conversion_impossible? && @enc_name != :"Identity-H" && @enc_name != :"Identity-V"
    end

    #: (Integer) -> String
    def little_boxes(times)
      codepoints = [ PDF::Reader::Encoding::UNKNOWN_CHAR ] * times
      ret = codepoints.pack("U*")
      ret.force_encoding("UTF-8")
      ret
    end

    #: (String) -> String
    def convert_to_utf8(str)
      ret = str.unpack(unpack).map! { |c|
        codepoint = @mapping[c.to_i] || c
        valid_unicode_scalar?(codepoint.to_i) ? codepoint : UNKNOWN_CHAR
      }.pack("U*")
      ret.force_encoding("UTF-8")
      ret
    end

    # true if the integer is a Unicode scalar value that can be encoded as
    # UTF-8. Surrogates (U+D800..U+DFFF) and code points above U+10FFFF are
    # excluded, as packing them produces invalid UTF-8 byte sequences.
    #: (Integer) -> bool
    def valid_unicode_scalar?(codepoint)
      codepoint.between?(0, 0xD7FF) || codepoint.between?(0xE000, 0x10FFFF)
    end

    #: (Symbol) -> String
    def get_unpack(enc)
      case enc
      when CMAP_NAME, :UTF16Encoding
        "n*"
      else
        "C*"
      end
    end

    #: (Symbol) -> String?
    def get_mapping_file(enc)
      case enc
      when CMAP_NAME, :UTF16Encoding then
        nil
      when :MacRomanEncoding then
        File.dirname(__FILE__) + "/encodings/mac_roman.txt"
      when :MacExpertEncoding then
        File.dirname(__FILE__) + "/encodings/mac_expert.txt"
      when :PDFDocEncoding then
        File.dirname(__FILE__) + "/encodings/pdf_doc.txt"
      when :SymbolEncoding then
        File.dirname(__FILE__) + "/encodings/symbol.txt"
      when :WinAnsiEncoding then
        File.dirname(__FILE__) + "/encodings/win_ansi.txt"
      when :ZapfDingbatsEncoding then
        File.dirname(__FILE__) + "/encodings/zapf_dingbats.txt"
      else
        File.dirname(__FILE__) + "/encodings/standard.txt"
      end
    end

    #: (String) -> Hash[Integer, Integer]
    def build_file_mapping(file)
      mapping = DEFAULT_MAPPING.dup
      File.open(file, "r:BINARY") do |f|
        f.each do |l|
          if l =~ /\A([0-9A-Za-z]+);([0-9A-F]{4})/
            mapping[$1.to_i(16)] = $2.to_i(16)
          end
        end
      end
      mapping.freeze
    end

  end
end
