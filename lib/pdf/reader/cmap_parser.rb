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

  # Builds a CMap from the string representation commonly found in PDFs, by interpreting it with
  # a small PostScript-style operand stack machine (PDF 32000-1:2008 sections 9.7.5 and 9.10.3)
  #
  class CMapParser # :nodoc:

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

    # Parse CMap data and return it as a finished CMap. The optional cmap argument is only for the
    # deprecated CMap.new(data), which parses into itself.
    #
    #: (String, ?PDF::Reader::CMap) -> PDF::Reader::CMap
    def self.parse(data, cmap = CMap.new)
      new(cmap).process_data(data)
      cmap.finish
    end

    #: (PDF::Reader::CMap) -> void
    def initialize(cmap)
      @cmap = cmap
    end

    # Interpret CMap data with a small PostScript-style operand stack machine (PDF 32000-1:2008
    # sections 9.7.5 and 9.10.3). Non-operator tokens are pushed onto the operand stack; recognized
    # operators pop their operands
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

    private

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

        @cmap.add_codespace(first, last)
      end
    end

    #: (Array[untyped]) -> void
    def process_cidchar_instructions(instructions)
      instructions.each_slice(2) do |code, cid|
        next unless code.is_a?(String) && cid.is_a?(Integer)

        @cmap.add_cidchar(bytes_to_code(code), cid)
      end
    end

    #: (Array[untyped]) -> void
    def process_cidrange_instructions(instructions)
      instructions.each_slice(3) do |first, last, cid|
        next unless first.is_a?(String) && last.is_a?(String) && cid.is_a?(Integer)

        @cmap.add_cidrange(bytes_to_code(first), bytes_to_code(last), cid)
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
        @cmap.add_bfchar(find, replace) if find && replace.any?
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

      return if start_code.nil? || end_code.nil?

      @cmap.add_bfrange(start_code, end_code, dst)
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

        @cmap.add_bfchar(code, str_to_int(dst_char))
      end
    end
  end
end
