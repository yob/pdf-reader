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

  # Wraps a string containing a PDF CMap and interprets it with a small
  # PostScript-style operand stack machine, providing methods to unpack
  # character codes, map codes to CIDs, and decode codes to Unicode
  # codepoints (PDF 32000-1:2008 sections 9.7.5 and 9.10.3).
  #
  class CMap # :nodoc:

    # PostScript and CMap operators recognized by the operand stack machine.
    # Each maps a keyword token to the action executed when that token is read.
    CMAP_KEYWORDS = {
      "begincodespacerange" => :begin_section,
      "endcodespacerange"   => :end_codespacerange,
      "beginbfchar"         => :begin_section,
      "endbfchar"           => :end_bfchar,
      "beginbfrange"        => :begin_section,
      "endbfrange"          => :end_bfrange,
      "begincidchar"        => :begin_section,
      "endcidchar"          => :end_cidchar,
      "begincidrange"       => :begin_section,
      "endcidrange"         => :end_cidrange,
      "beginnotdefchar"     => :begin_section,
      "endnotdefchar"       => :clear_stack,
      "beginnotdefrange"    => :begin_section,
      "endnotdefrange"      => :clear_stack,
      "begincmap"           => :clear_stack,
      "endcmap"             => :clear_stack,
      "begin"               => :pop_one,
      "end"                 => :noop,
      "def"                 => :pop_two,
      "pop"                 => :pop_one,
      "usecmap"             => :pop_one,
      "dict"                => :noop,
      "dup"                 => :dup_top,
      "findresource"        => :pop_one,
      "defineresource"      => :pop_two,
    } #: Hash[String, Symbol]

    # Indicates the start of a UTF-16 surrogate pair, see
    # https://en.wikipedia.org/wiki/Universal_Character_Set_characters
    HIGH_SURROGATE_RANGE = (0xD800..0xDBFF) #: Range[Integer]

    EMPTY_CODEPOINTS = [].freeze #: Array[Integer]

    TWO_BYTE_CODES = "1 begincodespacerange <0000> <FFFF> endcodespacerange " #: String

    # Identity-H and Identity-V read 2 byte codes and map each one to the same CID
    # (PDF 32000-1:2008 section 9.7.5.2)
    IDENTITY_DATA = TWO_BYTE_CODES + "1 begincidrange <0000> <FFFF> 0 endcidrange " #: String

    # The predefined Unicode CMaps, like UniJIS-UCS2-H or UniGB-UTF16-V, use UTF-16BE codes, so
    # each 2 byte code is the character it draws (PDF 32000-1:2008 section 9.7.5.2)
    UNICODE_NAME = /\AUni[A-Za-z0-9]+-(UCS2|UTF16)(-HW)?-[HV]\z/ #: Regexp

    # Decodes each 2 byte code as the codepoint with the same value
    CODES_AS_UNICODE = "1 beginbfrange <0000> <FFFF> <0000> endbfrange" #: String

    # Predefined CMaps whose codes are a legacy encoding that Ruby can transcode, keyed by name
    # without -H or -V. Each has the Ruby encoding and the codespace ranges from Adobe's CMap
    # file, and we generate the CMap's bfchar data by transcoding every code in those ranges.
    # This is good enough for now, but one day we may vendor Adobe's predefined CMaps instead.
    ENCODED_CMAPS = {
      "90ms-RKSJ" => ["Windows-31J", [%w{00 80}, %w{8140 9FFC}, %w{A0 DF}, %w{E040 FCFC}]],
    } #: Hash[String, [String, Array[[String, String]]]]

    # Generating a CMap from ENCODED_CMAPS takes a noticeable fraction of a second, so each one
    # is built once per process
    @encoded_cmaps = {} #: Hash[String, PDF::Reader::CMap]

    #: () -> PDF::Reader::CMap
    def self.identity
      new(IDENTITY_DATA)
    end

    # A predefined CMap, by name. We don't ship their code to CID mappings yet, so they all
    # read 2 byte codes, only Identity-H and Identity-V map them to CIDs, and only the Unicode
    # ones say which character each code draws (#735)
    #
    #: (Symbol | nil) -> PDF::Reader::CMap
    def self.predefined(name)
      if name == :"Identity-H" || name == :"Identity-V"
        # Identity-H and Identity-V codes are CIDs, but we've always read them as codepoints
        new(IDENTITY_DATA + CODES_AS_UNICODE)
      elsif name.to_s =~ UNICODE_NAME
        new(TWO_BYTE_CODES + CODES_AS_UNICODE)
      elsif name.nil?
        identity
      elsif (encoded = ENCODED_CMAPS[base = name.to_s.sub(/-[HV]\z/, "")])
        @encoded_cmaps[base] ||= new(transcoded_data(encoded[0], encoded[1]))
      else
        new(TWO_BYTE_CODES)
      end
    end

    # CMap data with the given codespace ranges, and a bfchar entry for every code in them
    # that the Ruby encoding can transcode
    #
    #: (String, Array[[String, String]]) -> String
    def self.transcoded_data(encoding, codespaces)
      chars = codespaces.flat_map { |first, last| codes_in_range(first, last) }.map { |hex|
        begin
          utf16 = [hex].pack("H*").force_encoding(encoding).encode("UTF-16BE")
          "<#{hex}> <#{utf16.unpack("H*").first}>"
        rescue EncodingError
          nil
        end
      }.compact
      "#{codespaces.size} begincodespacerange " \
        "#{codespaces.map { |first, last| "<#{first}> <#{last}>" }.join(" ")} endcodespacerange " \
        "#{chars.size} beginbfchar #{chars.join(" ")} endbfchar"
    end
    private_class_method :transcoded_data

    # Every code in a codespace range, in hex. Each byte varies separately, so <8140> <9FFC>
    # covers 0x81 to 0x9F followed by 0x40 to 0xFC.
    #
    #: (String, String) -> Array[String]
    def self.codes_in_range(first, last)
      highs = [last].pack("H*").bytes
      [first].pack("H*").bytes.each_with_index.inject([""]) { |prefixes, (low, i)|
        prefixes.product((low..highs.fetch(i)).map { |byte| format("%02X", byte) }).map(&:join)
      }
    end
    private_class_method :codes_in_range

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
      # The bytes of the first and last code in each codespace range
      @codespaces = [] #: Array[[Array[Integer], Array[Integer]]]
      # cidrange sections are stored like bfrange ones, as [start_code, end_code, start_cid]
      @cids = {} #: Hash[Integer, Integer]
      @cid_ranges = [] #: Array[[Integer, Integer, Integer]]
      process_data(data)
      @unpack_format = fast_unpack_format #: String?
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

    # Split a string into character codes using the codespace ranges (PDF 32000-1:2008
    # section 9.7.6.2): each code is the shortest run of bytes that falls in a range. Bytes
    # that don't start a valid code are read as a code of the shortest range's length. A CMap
    # with no codespace ranges reads 1 byte codes, as we always did for embedded CMaps.
    #
    #: (String) -> Array[Integer]
    def unpack(str)
      format = @unpack_format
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

    # Interpret CMap data with a small PostScript-style operand stack machine
    # (PDF 32000-1:2008 sections 9.7.5 and 9.10.3). Non-operator tokens are
    # pushed onto the operand stack; recognized operators pop their operands
    # and act on them, while unknown operators are ignored safely.
    #
    #: (String) -> void
    def process_data(data)
      parser = build_parser(data)
      stack = [] #: Array[untyped]

      until (token = parser.parse_token).nil?
        if token.is_a?(Token)
          execute_operator(token, stack)
        else
          stack << token
        end
      end
    end

    #: (PDF::Reader::Token, Array[untyped]) -> void
    def execute_operator(token, stack)
      action = CMAP_KEYWORDS[token]
      return if action.nil?

      case action
      when :begin_section, :clear_stack then stack.clear
      when :pop_one then stack.pop
      when :pop_two then stack.pop(2)
      when :dup_top then stack << stack.last unless stack.empty?
      when :end_bfchar, :end_bfrange, :end_codespacerange, :end_cidchar, :end_cidrange
        execute_end_operator(action, stack)
      end
    end

    #: (Symbol, Array[untyped]) -> void
    def execute_end_operator(action, stack)
      operands = stack.dup
      stack.clear
      case action
      when :end_bfchar then process_bfchar_instructions(bf_operands(operands))
      when :end_bfrange then process_bfrange_instructions(bf_operands(operands))
      when :end_codespacerange then process_codespace_instructions(cid_operands(operands))
      when :end_cidchar then process_cidchar_instructions(cid_operands(operands))
      when :end_cidrange then process_cidrange_instructions(cid_operands(operands))
      end
    end

    # Keep only string and array operands for bfchar / bfrange sections so stray
    # numeric tokens or unknown barewords are ignored.
    #
    #: (Array[untyped]) -> Array[Array[untyped] | String]
    def bf_operands(operands)
      operands.select { |op| op.is_a?(String) || op.is_a?(Array) }
    end

    # Keep only string and integer operands for codespacerange / cidchar / cidrange.
    #
    #: (Array[untyped]) -> Array[String | Integer]
    def cid_operands(operands)
      operands.select { |op| op.is_a?(String) || op.is_a?(Integer) }
    end

    #: (Array[untyped]) -> void
    def process_codespace_instructions(instructions)
      instructions.each_slice(2) do |first, last|
        next unless first.is_a?(String) && last.is_a?(String)
        next if first.bytesize != last.bytesize || !first.bytesize.between?(1, 4)

        @codespaces << [first.bytes, last.bytes]
      end
    end

    #: (Array[untyped]) -> void
    def process_cidchar_instructions(instructions)
      instructions.each_slice(2) do |code, cid|
        next unless code.is_a?(String) && cid.is_a?(Integer)

        @cids[bytes_to_code(code)] = cid
      end
    end

    #: (Array[untyped]) -> void
    def process_cidrange_instructions(instructions)
      instructions.each_slice(3) do |first, last, cid|
        next unless first.is_a?(String) && last.is_a?(String) && cid.is_a?(Integer)

        @cid_ranges << [bytes_to_code(first), bytes_to_code(last), cid]
      end
    end

    #: (String) -> Integer
    def bytes_to_code(str)
      str.bytes.inject(0) { |code, byte| (code << 8) | byte }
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

    #: (Array[Array[untyped] | String]) -> void
    def process_bfchar_instructions(instructions)
      instructions.each_slice(2) do |one, two|
        find    = source_code(one.to_s)
        replace = str_to_int(two.to_s)
        if find && replace.any?
          @map[find] = replace
        end
      end
    end

    #: (Array[Array[untyped] | String]) -> void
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

    #: (String, String, Array[untyped]) -> void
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
        next unless dst_char.is_a?(String)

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
