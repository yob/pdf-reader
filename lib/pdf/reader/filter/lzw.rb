# coding: utf-8
# typed: strict
# frozen_string_literal: true

#
class PDF::Reader
  module Filter # :nodoc:
    # implementation of the LZW stream filter
    class Lzw

      #: (?Hash[untyped, untyped], ?Integer) -> void
      def initialize(options = {}, max_bytes = Filter::MAX_OUTPUT_BYTES)
        @options = options
        @max_bytes = max_bytes
      end

      ################################################################################
      # Decode the specified data with the LZW compression algorithm
      #: (String) -> String
      def filter(data)
        data = PDF::Reader::LZW.decode(data, @max_bytes)
        Depredict.new(@options).filter(data)
      end
    end
  end
end
