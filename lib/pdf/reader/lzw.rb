# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF

  class Reader

    # A general class for decoding LZW compressed data. LZW can be
    # used in PDF files to compresses streams, usually for image data sourced
    # from a TIFF file.
    #
    # See the following links for more information:
    #
    #   ref http://www.fileformat.info/format/tiff/corion-lzw.htm
    #   ref http://marknelson.us/1989/10/01/lzw-data-compression/
    #
    # The PDF spec also has some data on the algorithm.
    #
    class LZW # :nodoc:

      # Wraps an LZW encoded string
      class BitStream # :nodoc:

        #: (String, Integer) -> void
        def initialize(data, bits_in_chunk)
          @data = data
          @data.force_encoding("BINARY")
          @current_pos = 0 #: Integer
          @bits_left_in_byte = 8 #: Integer
          @bits_in_chunk = 0 #: Integer
          set_bits_in_chunk(bits_in_chunk)
        end

        #: (Integer) -> void
        def set_bits_in_chunk(bits_in_chunk)
          raise MalformedPDFError, "invalid LZW bits" if bits_in_chunk < 9 || bits_in_chunk > 12

          @bits_in_chunk = bits_in_chunk
        end

        #: () -> Integer
        def read
          bits_left_in_chunk = @bits_in_chunk
          chunk = -1
          while bits_left_in_chunk > 0 and @current_pos < @data.size
            chunk = 0 if chunk < 0
            codepoint = @data[@current_pos, 1].to_s.unpack("C*")[0].to_i
            current_byte = codepoint & (2**@bits_left_in_byte - 1).to_i #clear consumed bits
            dif = bits_left_in_chunk - @bits_left_in_byte
            if dif > 0 then  current_byte <<= dif
            elsif dif < 0 then  current_byte >>= dif.abs
            end
            chunk |= current_byte #add bits to result
            bits_left_in_chunk = if dif >= 0 then dif else 0 end
            @bits_left_in_byte = if dif < 0 then dif.abs else 0 end
            if @bits_left_in_byte.zero? #next byte
              @current_pos += 1
              @bits_left_in_byte = 8
            end
          end
          # The bits left over at the end of the data are padding, not a code
          bits_left_in_chunk > 0 ? -1 : chunk
        end
      end

      CODE_EOD = 257 #: Integer #end of data
      CODE_CLEAR_TABLE = 256 #: Integer #clear table
      MAX_CODE = 4095 #: Integer #largest code that fits in 12 bits

      # stores de pairs code => string
      class StringTable
        #: Integer
        attr_reader :string_table_pos

        #: () -> void
        def initialize
          @data = Hash.new #: Hash[Integer, String]
          # The initial code
          @string_table_pos = 258 #: Integer
        end

        #if code less than 258 return fixed string
        #: (Integer) -> String?
        def [](key)
          if key > 257
            @data[key]
          else
            key.chr
          end
        end

        # Codes are at most 12 bits, so entries past 4095 could never be read.
        # Valid streams clear the table before it fills; for streams that don't,
        # storing more entries only wastes memory.
        #: (String) -> void
        def add(string)
          return if @string_table_pos > MAX_CODE

          @data.store(@string_table_pos, string)
          @string_table_pos += 1
        end
      end

      # Decompresses a LZW compressed string.
      #
      # By default the size of the codes increases one code earlier than necessary.
      # When early_change is 0, it increases as late as possible.
      #
      #: (String, ?Integer, ?Integer) -> String
      def self.decode(data, max_bytes = PDF::Reader::Filter::MAX_OUTPUT_BYTES, early_change = 1)
        stream = BitStream.new(data.to_s, 9) # size of codes between 9 and 12 bits
        string_table = StringTable.new
        result = "".dup
        old_code = nil #: Integer?
        until (code = stream.read) == CODE_EOD
          break if code < 0 # the data ended without an EOD code

          if code == CODE_CLEAR_TABLE
            stream.set_bits_in_chunk(9)
            string_table = StringTable.new
            old_code = nil
          elsif old_code.nil? && code < CODE_CLEAR_TABLE
            # The first code after the table is cleared has no previous code to build an entry from
            result << string_table[code].to_s
            old_code = code
          else
            string = string_table[code]
            if string
              result << string
              string_table.add create_new_string(string_table, old_code, code)
              old_code = code
            else
              new_string = create_new_string(string_table, old_code, old_code)
              result << new_string
              string_table.add new_string
              old_code = code
            end
            #increase de size of the codes when limit reached
            if string_table.string_table_pos == 512 - early_change
              stream.set_bits_in_chunk(10)
            elsif string_table.string_table_pos == 1024 - early_change
              stream.set_bits_in_chunk(11)
            elsif string_table.string_table_pos == 2048 - early_change
              stream.set_bits_in_chunk(12)
            end
          end
          PDF::Reader::Filter.check_output_size!(result.bytesize, max_bytes)
        end
        result
      end

      #: (PDF::Reader::LZW::StringTable, Integer?, Integer?) -> String
      def self.create_new_string(string_table, some_code, other_code)
        raise MalformedPDFError, "invalid LZW data" if some_code.nil? || other_code.nil?

        item_one = string_table[some_code]
        item_two = string_table[other_code]

        if item_one && item_two
          item_one + item_two.chr
        else
          raise MalformedPDFError, "invalid LZW data"
        end
      end
      private_class_method :create_new_string

    end
  end
end
