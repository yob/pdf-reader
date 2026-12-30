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

require 'pdf/reader/width_calculator'


class PDF::Reader
  # Represents a single font PDF object and provides some useful methods
  # for extracting info. Mainly used for converting text to UTF-8.
  #
  class Font
    #: type widthCalculator = (
    #|   PDF::Reader::WidthCalculator::TypeZero |
    #|   PDF::Reader::WidthCalculator::BuiltIn |
    #|   PDF::Reader::WidthCalculator::TypeOneOrThree |
    #|   PDF::Reader::WidthCalculator::TrueType |
    #|   PDF::Reader::WidthCalculator::Composite
    #| )

    #: Symbol?
    attr_accessor :subtype

    #: PDF::Reader::Encoding
    attr_accessor :encoding

    #: Array[PDF::Reader::Font]
    attr_accessor :descendantfonts

    #: PDF::Reader::CMap | nil
    attr_accessor :tounicode

    # A Type0 font's Encoding is a CMap that splits strings into codes and maps each code to
    # a CID. Other fonts have none. Type0 fonts still have an encoding, for compatibility, but
    # nothing reads it.
    #
    #: PDF::Reader::CMap | nil
    attr_reader :cmap

    #: Array[Numeric]
    attr_reader :widths

    #: Integer?
    attr_reader :first_char

    #: Integer?
    attr_reader :last_char

    #: Symbol?
    attr_reader :basefont

    #: PDF::Reader::FontDescriptor?
    attr_reader :font_descriptor

    #: Array[Numeric]
    attr_reader :cid_widths

    #: Numeric
    attr_reader :cid_default_width

    #: (PDF::Reader::ObjectHash, Hash[Symbol, untyped]) -> void
    def initialize(ohash, obj)
      @ohash = ohash
      @tounicode = nil #: PDF::Reader::CMap | nil
      @cmap = nil #: PDF::Reader::CMap | nil
      @descendantfonts = [] #: Array[PDF::Reader::Font]
      @widths = [] #: Array[Numeric]
      @first_char = nil #: Integer?
      @last_char = nil #: Integer?
      @basefont = nil #: Symbol?
      @font_descriptor = nil #: PDF::Reader::FontDescriptor?
      @cid_widths = [] #: Array[Numeric]
      @cid_default_width = 0 #: Numeric
      @encoding = PDF::Reader::Encoding.new(:StandardEncoding) #: PDF::Reader::Encoding
      @cached_widths = {} #: Hash[Integer, Numeric]
      @font_matrix = nil #: Array[Numeric] | nil

      # the descriptor comes first, because the default encoding depends on its flags
      extract_descriptor(obj)
      extract_base_info(obj)
      extract_type3_info(obj)
      extract_descendants(obj)
      @width_calc = build_width_calculator #: widthCalculator
      @utf8_cache = {} #: Hash[Integer, String]
    end

    #: (Integer | String | Array[Integer | String]) -> String
    def to_utf8(params)
      if @tounicode
        if params.is_a?(Integer)
          cached = @utf8_cache[params]
          return cached unless cached.nil?
          result = to_utf8_via_cmap(params, @tounicode)
          @utf8_cache[params] = result
          result
        else
          to_utf8_via_cmap(params, @tounicode)
        end
      elsif (cmap = @cmap)
        type0_to_utf8(params, cmap)
      else
        to_utf8_via_encoding(params)
      end
    end

    # Split a string into character codes. Type0 fonts use their CMap, other fonts their
    # encoding. String#unpack returns an array of many types, but encoding.unpack is always
    # "C*" or "n*" so we know the array is always integers
    #: (String) -> Array[Integer]
    def unpack(data)
      cmap = @cmap
      return cmap.unpack(data) if cmap

      TypeCheck.cast_to_int_array!(data.unpack(encoding.unpack))
    end

    # looks up the specified character code and returns a value that is in (pdf)
    # glyph space, which is 1000 glyph units = 1 text space unit. For a CIDFont, which is
    # only ever used through a Type0 font, the value is a CID.
    #: (Integer | String) -> Numeric
    def glyph_width(code)
      if code.is_a?(String)
        code = unpack(code).first
        raise MalformedPDFError, "character code missing" if code.nil?
      end

      @cached_widths[code] ||= @width_calc.glyph_width(code)
    end

    # In most cases glyph width is converted into text space with a simple divide by 1000.
    #
    # However, Type3 fonts provide their own FontMatrix that's used for the transformation.
    #
    #: (Integer | String) -> Numeric
    def glyph_width_in_text_space(code)
      glyph_width_in_glyph_space = glyph_width(code)

      if @subtype == :Type3
        pt1 = font_matrix_transform(Point::ZERO_ZERO)
        pt2 = font_matrix_transform(Point.new(glyph_width_in_glyph_space, 0))
        (pt2.x - pt1.x).abs.round(2)
      else
        glyph_width_in_glyph_space / 1000.0
      end
    end

    private

    # Only valid for Type3 fonts
    #
    # transforming (0,0) is a really common case, so optimise for it to
    # avoid unnecessary object allocations
    #
    #: (PDF::Reader::Point) -> PDF::Reader::Point
    def font_matrix_transform(pt)
      return pt if @font_matrix.nil?

      matrix = TransformationMatrix.new(
        @font_matrix[0] || 0, @font_matrix[1] || 0,
        @font_matrix[2] || 0, @font_matrix[3] || 0,
        @font_matrix[4] || 0, @font_matrix[5] || 0,
      )

      if pt.x == 0 && pt.y == 0
        Point.new(matrix.e, matrix.f)
      else
        Point.new(
          (matrix.a * pt.x) + (matrix.c * pt.y) + (matrix.e),
          (matrix.b * pt.x) + (matrix.d * pt.y) + (matrix.f)
        )
      end
    end

    #: (Symbol | String | nil) -> PDF::Reader::Encoding
    def default_encoding(font_name)
      case font_name.to_s
      when "Symbol" then
        PDF::Reader::Encoding.new(:SymbolEncoding)
      when "ZapfDingbats" then
        PDF::Reader::Encoding.new(:ZapfDingbatsEncoding)
      else
        if symbolic_truetype?
          # PDF 32000-1:2008 section 9.6.6.4: a symbolic TrueType font with no Encoding
          # maps codes to glyphs through the font's own cmap, using the (1,0) Mac Roman
          # subtable when there's no (3,0) one. Reading the codes as Mac Roman gives the
          # characters that (1,0) cmap draws (#216)
          PDF::Reader::Encoding.new(:MacRomanEncoding)
        else
          PDF::Reader::Encoding.new(:StandardEncoding)
        end
      end
    end

    # true for a TrueType font whose descriptor has the Symbolic flag (bit 3)
    #: () -> bool
    def symbolic_truetype?
      fd = @font_descriptor
      @subtype == :TrueType && !fd.nil? && fd.font_flags & 4 != 0
    end

    #: () -> widthCalculator
    def build_width_calculator
      if @subtype == :Type0
        PDF::Reader::WidthCalculator::TypeZero.new(self)
      elsif @subtype == :Type1
        if @font_descriptor.nil?
          PDF::Reader::WidthCalculator::BuiltIn.new(self)
        else
          PDF::Reader::WidthCalculator::TypeOneOrThree .new(self)
        end
      elsif @subtype == :Type3
        PDF::Reader::WidthCalculator::TypeOneOrThree.new(self)
      elsif @subtype == :TrueType
        if @font_descriptor
          PDF::Reader::WidthCalculator::TrueType.new(self)
        else
          # A TrueType font that isn't embedded. Most readers look for a version on the
          # local system and fallback to a substitute. For now, we go straight to a substitute
          PDF::Reader::WidthCalculator::BuiltIn.new(self)
        end
      elsif @subtype == :CIDFontType0 || @subtype == :CIDFontType2
        PDF::Reader::WidthCalculator::Composite.new(self)
      else
        PDF::Reader::WidthCalculator::TypeOneOrThree.new(self)
      end
    end

    #: (Hash[Symbol, untyped]) -> PDF::Reader::Encoding
    def build_encoding(obj)
      if obj[:Encoding].is_a?(Symbol)
        # one of the standard encodings, referenced by name
        # TODO pass in a standard shape, always a Hash
        PDF::Reader::Encoding.new(obj[:Encoding])
      elsif obj[:Encoding].is_a?(Hash) || obj[:Encoding].is_a?(PDF::Reader::Stream)
        # ZapfDingbats glyph names (a1 to a191) only mean dingbats in a dingbats font, as in
        # pdf.js. Other fonts can use names like a73 for different characters.
        glyphlist = PDF::Reader::GlyphHash.new(dingbats: !!(@basefont.to_s =~ /Dingbats/i))
        PDF::Reader::Encoding.new(add_built_in_encoding(obj[:Encoding]), glyphlist)
      elsif obj[:Encoding].nil?
        encoding = default_encoding(@basefont)
        encoding.differences = built_in_encoding unless built_in_encoding.empty?
        encoding
      else
        raise MalformedPDFError, "Unexpected type for Encoding (#{obj[:Encoding].class})"
      end
    end

    # PDF 32000-1:2008 section 9.6.6.1: without a BaseEncoding, the Differences of an embedded
    # font are from the font's built-in encoding
    #: (untyped) -> untyped
    def add_built_in_encoding(encoding)
      return encoding if !encoding.is_a?(Hash) || encoding.has_key?(:BaseEncoding)
      return encoding if built_in_encoding.empty?

      differences = @ohash.deref_array(encoding[:Differences]) || []
      encoding.merge(Differences: built_in_encoding + differences)
    end

    # The built-in encoding of an embedded Type 1 font, in the format of a Differences array. The
    # maths fonts of LaTeX rely on it, their code for "{" is the "f" of StandardEncoding. Names
    # like H17075 only number a glyph, so they can't tell us its character.
    #: () -> Array[untyped]
    def built_in_encoding
      fd = @font_descriptor
      return [] if fd.nil? || ![:Type1, :MMType1].include?(@subtype)

      fd.type1_encoding.reject { |_, name| name =~ /\A[A-Za-z]{1,2}\d+\z/ }.to_a.flatten(1)
    end

    # PDF 32000-1:2008 section 9.7.5: a Type0 font's Encoding is an embedded CMap stream or
    # the name of a predefined CMap
    #
    #: (Hash[Symbol, untyped]) -> PDF::Reader::CMap
    def build_cmap(obj)
      encoding = @ohash.deref(obj[:Encoding])
      if encoding.is_a?(PDF::Reader::Stream)
        PDF::Reader::CMap.from_string(encoding.unfiltered_data)
      else
        PDF::Reader::CMap.predefined(encoding.is_a?(Symbol) ? encoding : nil, collection(obj))
      end
    end

    # The character collection of a Type0 font's descendant, like "Adobe-Japan1", from its
    # CIDSystemInfo (PDF 32000-1:2008 section 9.7.3)
    #
    #: (Hash[Symbol, untyped]) -> String?
    def collection(obj)
      descendant = @ohash.deref_hash(Array(@ohash.deref(obj[:DescendantFonts])).first) || {}
      info = @ohash.deref_hash(descendant[:CIDSystemInfo]) || {}
      registry = @ohash.deref(info[:Registry])
      ordering = @ohash.deref(info[:Ordering])
      "#{registry}-#{ordering}" if registry.is_a?(String) && ordering.is_a?(String)
    end

    #: (Hash[Symbol, untyped]) -> void
    def extract_base_info(obj)
      @subtype  = @ohash.deref_name(obj[:Subtype])
      @basefont = @ohash.deref_name(obj[:BaseFont])
      @encoding = build_encoding(obj)
      @cmap = build_cmap(obj) if @subtype == :Type0
      @widths   = @ohash.deref_array_of_numbers(obj[:Widths]) || []
      @first_char = @ohash.deref_integer(obj[:FirstChar])
      @last_char = @ohash.deref_integer(obj[:LastChar])

      # CID Fonts are not required to have a W or DW entry, if they don't exist,
      # the default cid width = 1000, see Section 9.7.4.1 PDF 32000-1:2008 pp 269
      @cid_widths         = @ohash.deref_array(obj[:W])  || []
      @cid_default_width  = @ohash.deref_number(obj[:DW]) || 1000

      if obj[:ToUnicode]
        # ToUnicode is optional for Type1 and Type3
        begin
          stream = @ohash.deref_stream(obj[:ToUnicode])
          if stream
            @tounicode = PDF::Reader::CMap.from_string(stream.unfiltered_data)
          end
        rescue PDF::Reader::MalformedPDFError => e
          # If ToUnicode exists but isn't a stream, lets pretend it didn't exist. We
          # can't do anything with it unless it's a stream with a CMap
          unless e.message == "expected object to be a Stream or nil"
            raise e
          end
        end
      end
    end

    #: (Hash[Symbol, untyped]) -> void
    def extract_type3_info(obj)
      if @subtype == :Type3
        @font_matrix = @ohash.deref_array_of_numbers(obj[:FontMatrix]) || [
          0.001, 0, 0, 0.001, 0, 0
        ]
      end
    end

    #: (Hash[Symbol, untyped]) -> void
    def extract_descriptor(obj)
      if obj[:FontDescriptor]
        # create a font descriptor object if we can, in other words, unless this is
        # a CID Font
        fd = @ohash.deref_hash(obj[:FontDescriptor]) || {}
        @font_descriptor = PDF::Reader::FontDescriptor.new(@ohash, fd)
      else
        @font_descriptor = nil
      end
    end

    #: (Hash[Symbol, untyped]) -> void
    def extract_descendants(obj)
      # per PDF 32000-1:2008 pp. 280 :DescendentFonts is:
      # A one-element array specifying the CIDFont dictionary that is the
      # descendant of this Type 0 font.
      if obj[:DescendantFonts]
        descendants = @ohash.deref_array(obj[:DescendantFonts]) || []
        @descendantfonts = descendants.map { |desc|
          PDF::Reader::Font.new(@ohash, @ohash.deref_hash(desc) || {})
        }
      else
        @descendantfonts = []
      end
    end

    # Convert character codes to UTF8 text using a ToUnicode CMap. In some rare case a PDF will
    # only use a ToUnicde CMap for some codes when the underlying font is a simple
    # one - in this case we fallback to using the encoding to convert to utf8
    #
    #: (Integer | String | Array[Integer | String], PDF::Reader::CMap) -> String
    def to_utf8_via_cmap(params, cmap)
      case params
      when Integer
        codepoints = cmap.decode(params)
        if codepoints.size > 0 || @subtype == :Type0
          codepoints.pack("U*")
        else
          to_utf8_via_encoding(params)
        end
      when String
        unpack(params).map { |code| to_utf8_via_cmap(code, cmap) }.join
      when Array
        params.collect { |param| to_utf8_via_cmap(param, cmap) }.join("")
      end
    end

    #: (Integer | String | Array[Integer | String]) -> String
    def to_utf8_via_encoding(params)
      if encoding.kind_of?(String)
        raise UnsupportedFeatureError, "font encoding '#{encoding}' currently unsupported"
      end

      case params
      when Integer
        encoding.int_to_utf8_string(params)
      when String
        encoding.to_utf8(params)
      when Array
        params.collect { |param| to_utf8_via_encoding(param) }.join("")
      end
    end

    # Convert a Type0 font's codes to UTF8 text when it has no ToUnicode
    #
    #: (Integer | String | Array[Integer | String], PDF::Reader::CMap) -> String
    def type0_to_utf8(params, cmap)
      case params
      when Integer
        type0_code_to_utf8(params, cmap)
      when String
        cmap.unpack(params).map { |code| type0_code_to_utf8(code, cmap) }.join
      when Array
        params.map { |param| type0_to_utf8(param, cmap) }.join
      end
    end

    # Convert one Type0 code to UTF8 using the font's CMap. Codes the CMap can't map become
    # a box.
    #
    #: (Integer, PDF::Reader::CMap) -> String
    def type0_code_to_utf8(code, cmap)
      codepoints = cmap.decode(code)
      codepoints = [PDF::Reader::Encoding::UNKNOWN_CHAR] if codepoints.empty?
      codepoints.map { |codepoint|
        unprintable?(codepoint) ? PDF::Reader::Encoding::UNKNOWN_CHAR : codepoint
      }.pack("U*").force_encoding("UTF-8")
    end

    # Control characters, which Encoding also turns into boxes, and values that aren't
    # Unicode scalars, which would make the string invalid UTF-8
    #
    #: (Integer) -> bool
    def unprintable?(codepoint)
      PDF::Reader::Encoding::CONTROL_CHARS.include?(codepoint) ||
        codepoint.between?(0xD800, 0xDFFF) || codepoint > 0x10FFFF
    end
  end
end
