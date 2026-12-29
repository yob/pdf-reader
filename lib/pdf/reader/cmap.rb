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

  # The tables of a PDF CMap: how to split strings into character codes, and how to map each
  # code to Unicode codepoints and to a CID (PDF 32000-1:2008 sections 9.7.5 and 9.10.3).
  # from_string and predefined build finished CMaps with CMapParser and PredefinedCMap, which
  # call the add_ methods, then finish.
  #
  class CMap # :nodoc:

    EMPTY_CODEPOINTS = [].freeze #: Array[Integer]

    # A finished CMap from CMap data, like a ToUnicode stream or an embedded Type0 Encoding
    #
    #: (String) -> PDF::Reader::CMap
    def self.from_string(data)
      CMapParser.parse(data)
    end

    # A finished predefined CMap, by the name a Type0 font gives as its Encoding. A font with
    # no Encoding passes nil. collection is the font's character collection, like
    # "Adobe-Japan1", which says what Identity-H and Identity-V codes mean.
    #
    #: (Symbol | nil, ?String?) -> PDF::Reader::CMap
    def self.predefined(name, collection = nil)
      PredefinedCMap.for(name, collection)
    end

    # Passing CMap data is deprecated. Use CMap.from_string instead.
    #
    #: (?String?) -> void
    def initialize(data = nil)
      @codespaces = [] #: Array[[Array[Integer], Array[Integer]]]
      @map = {} #: Hash[Integer, Array[Integer]]
      # bfrange sections are stored as [start_code, end_code, destination_codepoints] triples
      # rather than expanded into @map. A hostile range like <D800DC00> <DBFFDFFF> <0041> spans
      # over a million codes, so expanding it would let a tiny CMap exhaust memory and CPU.
      # This mirrors PDF::Reader::CidWidths.
      @ranges = [] #: Array[[Integer, Integer, Array[Integer]]]
      @cids = {} #: Hash[Integer, Integer]
      @cid_ranges = [] #: Array[[Integer, Integer, Integer]]
      @range_cache = {} #: Hash[Integer, Array[Integer]]
      @unpack_format = nil #: String?
      @finished = false #: bool
      return unless data

      $stderr.puts "Passing CMap data to PDF::Reader::CMap.new is deprecated," \
        " please use PDF::Reader::CMap.from_string instead"
      CMapParser.parse(data, self)
    end

    # Add a codespace range, given the bytes of its first and last code. Ranges whose codes
    # differ in length, or are longer than 4 bytes, are ignored.
    #
    #: (String, String) -> void
    def add_codespace(first, last)
      check_unfinished
      return if first.bytesize != last.bytesize || !first.bytesize.between?(1, 4)

      @codespaces << [first.bytes, last.bytes]
    end

    # Decode code as these codepoints
    #
    #: (Integer, Array[Integer]) -> void
    def add_bfchar(code, codepoints)
      check_unfinished
      @map[code] = codepoints
    end

    # Decode each code from start_code to end_code by incrementing the last of these
    # codepoints (PDF 32000-1:2008 section 9.10.3). Empty or backwards ranges are ignored.
    #
    #: (Integer, Integer, Array[Integer]) -> void
    def add_bfrange(start_code, end_code, codepoints)
      check_unfinished
      return if codepoints.empty? || start_code > end_code

      @ranges << [start_code, end_code, codepoints]
    end

    # Map code to this CID
    #
    #: (Integer, Integer) -> void
    def add_cidchar(code, cid)
      check_unfinished
      @cids[code] = cid
    end

    # Map each code from start_code to end_code to a CID, counting up from start_cid
    #
    #: (Integer, Integer, Integer) -> void
    def add_cidrange(start_code, end_code, start_cid)
      check_unfinished
      @cid_ranges << [start_code, end_code, start_cid]
    end

    # Stop the add_ methods changing this CMap, so lookups can be cached. The builders finish
    # the CMaps they return.
    #
    #: () -> self
    def finish
      @unpack_format = fast_unpack_format
      @finished = true
      self
    end

    #: () -> bool
    def finished?
      @finished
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
      return EMPTY_CODEPOINTS if @ranges.empty?
      return decode_from_ranges(code) unless @finished

      @range_cache[code] ||= decode_from_ranges(code)
    end

    # Split a string into character codes using the codespace ranges (PDF 32000-1:2008
    # section 9.7.6.2): each code is the shortest run of bytes that falls in a range. Bytes
    # that don't start a valid code are read as a code of the shortest range's length. A CMap
    # with no codespace ranges reads 1 byte codes, as we always did for embedded CMaps.
    #
    #: (String) -> Array[Integer]
    def unpack(str)
      format = @finished ? @unpack_format : fast_unpack_format
      return TypeCheck.cast_to_int_array!(str.unpack(format)) if format

      bytes = str.bytes
      return bytes if @codespaces.empty?

      shortest = @codespaces.map { |first, _| first.size }.min.to_i
      codes = []
      pos = 0
      while pos + shortest <= bytes.size
        length = code_length(bytes, pos) || shortest
        codes << (pos...(pos + length)).inject(0) { |code, i| (code << 8) | bytes.fetch(i) }
        pos += length
      end
      codes
    end

    # The CID for a character code, or nil when the CMap doesn't map it
    #
    #: (Integer) -> Integer?
    def cid(code)
      return @cids[code] if @cids.key?(code)

      @cid_ranges.reverse_each do |start_code, end_code, start_cid|
        return start_cid + (code - start_code) if code >= start_code && code <= end_code
      end
      nil
    end

    private

    #: () -> void
    def check_unfinished
      raise ArgumentError, "can't add to a CMap after finish" if @finished
    end

    # The length of the code that starts at pos, or nil when no codespace range matches.
    # Each byte is compared with the matching byte of the range, so <8140> <9FFC> doesn't
    # cover <9020> even though 0x9020 is between 0x8140 and 0x9FFC.
    #
    #: (Array[Integer], Integer) -> Integer?
    def code_length(bytes, pos)
      (1..4).each do |length|
        return nil if pos + length > bytes.size

        found = @codespaces.any? { |first, last|
          first.size == length && (0...length).all? { |i|
            bytes.fetch(pos + i).between?(first.fetch(i), last.fetch(i))
          }
        }
        return length if found
      end
      nil
    end

    # A CMap with one codespace range that covers every 1 or 2 byte code, like Identity-H,
    # can split strings with String#unpack, which is far faster than checking each code
    #
    #: () -> String?
    def fast_unpack_format
      return nil unless @codespaces.size == 1

      first, last = @codespaces.fetch(0)
      return nil unless first.all?(&:zero?) && last.all? { |byte| byte == 0xFF }

      if first.size == 1
        "C*"
      elsif first.size == 2
        "n*"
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
