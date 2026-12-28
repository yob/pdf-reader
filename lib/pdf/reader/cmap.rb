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

  # wraps a string containing a PDF CMap and provides convenience methods for
  # extracting various useful information.
  #
  class CMap # :nodoc:

    CMAP_KEYWORDS = {
      "begincodespacerange" => :noop,
      "endcodespacerange" => :noop,
      "beginbfchar" => :noop,
      "endbfchar" => :noop,
      "beginbfrange" => :noop,
      "endbfrange" => :noop,
      "begin" => :noop,
      "begincmap" => :noop,
      "def" => :noop
    } #: Hash[String, Symbol]

    # Indicates the start of a UTF-16 surrogate pair, see
    # https://en.wikipedia.org/wiki/Universal_Character_Set_characters
    HIGH_SURROGATE_RANGE = (0xD800..0xDBFF) #: Range[Integer]

    EMPTY_CODEPOINTS = [].freeze #: Array[Integer]

    #: (String) -> void
    def initialize(data)
      @map = {} #: Hash[Integer, Array[Integer]]
      # bfrange sections with a single destination string are stored as
      # [start_code, end_code, destination_codepoints] triples rather than
      # expanded into one @map entry per code. A hostile range like
      # <D800DC00> <DBFFDFFF> <0041> spans over a million codes, so expanding
      # it would let a tiny CMap exhaust memory and CPU. Storing the triple
      # and resolving codes on demand makes a wide range cost no more than a
      # narrow one. This mirrors PDF::Reader::CidWidths.
      @ranges = [] #: Array[[Integer, Integer, Array[Integer]]]
      @range_cache = {} #: Hash[Integer, Array[Integer]]
      process_data(data)
    end

    #: () -> Integer
    def size
      @ranges.reduce(@map.size) do |total, (start_code, end_code, _)|
        total + (end_code - start_code + 1)
      end
    end

    # Convert a character code into one or more Unicode codepoints.
    #
    # Returns an array of Integers.
    #
    #: (Integer) -> Array[Integer]
    def decode(code)
      return EMPTY_CODEPOINTS unless code.is_a?(Integer)
      return @map.fetch(code) if @map.key?(code)

      @range_cache[code] ||= decode_from_ranges(code)
    end

    private

    #: (String, ?Symbol) -> void
    def process_data(data, initial_mode = :none)
      parser = build_parser(data)
      mode = initial_mode
      instructions = []

      while token = parser.parse_token
        if token.is_a?(String) || token.is_a?(Array)
          if token == "beginbfchar"
            mode = :char
          elsif token == "endbfchar"
            process_bfchar_instructions(instructions)
            instructions = []
            mode = :none
          elsif token == "beginbfrange"
            mode = :range
          elsif token == "endbfrange"
            process_bfrange_instructions(instructions)
            instructions = []
            mode = :none
          elsif mode == :char
            instructions << token.to_s
          elsif mode == :range
            instructions << token
          end
        end
      end
    end


    #: (String) -> PDF::Reader::Parser
    def build_parser(instructions)
      buffer = Buffer.new(StringIO.new(instructions))
      Parser.new(buffer, operators: CMAP_KEYWORDS, relaxed_dictionaries: true)
    end

    # The following includes some manual decoding of UTF-16BE strings into unicode codepoints. In
    # theory we could replace all the UTF-16 code with something based on Ruby's encoding support:
    #
    #    str.dup.force_encoding("utf-16be").encode!("utf-8").unpack("U*")
    #
    # However, some cmaps contain broken surrogate pairs and the ruby encoding support raises an
    # exception when we try converting broken UTF-16 to UTF-8
    #
    #: (String) -> Array[Integer]
    def str_to_int(str)
      unpacked_string = if str.bytesize == 1 # UTF-8
        str.unpack("C*")
      else # UTF-16
         str.unpack("n*")
      end
      result = []
      while unpacked_string.any? do
        if unpacked_string.size >= 2 && HIGH_SURROGATE_RANGE.include?(unpacked_string.first.to_i)
          # this is a Unicode UTF-16 "Surrogate Pair" see Unicode Spec. Chapter 3.7
          # lets convert to a UTF-32. (the high bit is between 0xD800-0xDBFF, the
          # low bit is between 0xDC00-0xDFFF) for example: U+1D44E (U+D835 U+DC4E)
          point_one = unpacked_string.shift.to_i
          point_two = unpacked_string.shift.to_i
          result << (point_one - 0xD800) * 0x400 + (point_two - 0xDC00) + 0x10000
        elsif unpacked_string.size == 1 && HIGH_SURROGATE_RANGE.include?(unpacked_string.first.to_i)
            # the start of a surrogate pair but the pair is missing. Skip it
            unpacked_string.shift
        else
          result << unpacked_string.shift
        end
      end
      result
    end

    #: (String) -> Integer?
    def source_code(str)
      return str_to_int(str).first unless str.bytesize == 2

      str.unpack("n").first.to_i
    end

    #: (Array[String]) -> void
    def process_bfchar_instructions(instructions)
      instructions.each_slice(2) do |one, two|
        find    = source_code(one.to_s)
        replace = str_to_int(two.to_s)
        if find && replace.any?
          @map[find] = replace
        end
      end
    end

    #: (Array[Array[String] | String]) -> void
    def process_bfrange_instructions(instructions)
      instructions.each_slice(3) do |start, finish, to|
        if start.kind_of?(String) && finish.kind_of?(String) && to.kind_of?(String)
          bfrange_type_one(start, finish, to)
        elsif start.kind_of?(String) && finish.kind_of?(String) && to.kind_of?(Array)
          bfrange_type_two(start, finish, to)
        else
          raise MalformedPDFError, "invalid bfrange section"
        end
      end
    end

    #: (String, String, String) -> void
    def bfrange_type_one(start_code, end_code, dst)
      start_code = source_code(start_code)
      end_code   = source_code(end_code)
      dst        = str_to_int(dst)

      return if start_code.nil? || end_code.nil? || dst.empty?
      return if start_code > end_code

      # Store the range rather than expanding it. decode resolves individual
      # codes by incrementing the last codepoint (PDF 32000-1 §9.10.3).
      @ranges << [start_code, end_code, dst]
    end

    #: (String, String, Array[String]) -> void
    def bfrange_type_two(start_code, end_code, dst)
      start_code = source_code(start_code)
      end_code   = source_code(end_code)

      return if start_code.nil? || end_code.nil?

      # The destination array lists one string per code, so it is bounded by
      # the size of the CMap on disk. Walk the array rather than the range so
      # a short array paired with a huge range can't spin the CPU.
      dst.each_with_index do |dst_char, idx|
        code = start_code + idx
        break if code > end_code

        @map[code] = str_to_int(dst_char)
      end
    end

    # The explicit codepoints for a code covered by a stored bfrange, or an
    # empty array when no range matches. The last matching range wins, which
    # matches the old behaviour of expanding ranges into @map in order.
    #
    #: (Integer) -> Array[Integer]
    def decode_from_ranges(code)
      @ranges.reverse_each do |start_code, end_code, dst|
        next unless code >= start_code && code <= end_code

        return [*dst[0...-1], dst.last.to_i + (code - start_code)]
      end
      EMPTY_CODEPOINTS
    end
  end
end
