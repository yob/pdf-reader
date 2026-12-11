# coding: utf-8
# typed: strict
# frozen_string_literal: true


require 'zlib'

class PDF::Reader
  module Filter # :nodoc:
    # implementation of the Flate (zlib) stream filter
    class Flate

      ZLIB_AUTO_DETECT_ZLIB_OR_GZIP = 47 #: Integer  # Zlib::MAX_WBITS + 32
      ZLIB_RAW_DEFLATE              = -15 #: Integer # Zlib::MAX_WBITS * -1
      INPUT_CHUNK_BYTES             = 16 * 1024 #: Integer

      #: (?Hash[untyped, untyped], ?Integer) -> void
      def initialize(options = {}, max_bytes = Filter::MAX_OUTPUT_BYTES)
        @options = options
        @max_bytes = max_bytes
      end

      ################################################################################
      # Decode the specified data with the Zlib compression algorithm
      #: (String) -> String
      def filter(data)
        deflated = zlib_inflate(data) || zlib_inflate(data[0, data.bytesize-1])

        if deflated.nil?
          raise MalformedPDFError,
            "Error while inflating a compressed stream (no suitable inflation algorithm found)"
        end
        Depredict.new(@options).filter(deflated)
      end

      private

      #: (untyped) -> untyped
      def zlib_inflate(data)
        begin
          return inflate_with_limit(ZLIB_AUTO_DETECT_ZLIB_OR_GZIP, data)
        rescue Zlib::Error
          # by default, Ruby's Zlib assumes the data it's inflating
          # is RFC1951 deflated data, wrapped in a RFC1950 zlib container. If that
          # fails, swallow the exception and attempt to inflate the data as a raw
          # RFC1951 stream.
        end

        begin
          return inflate_with_limit(ZLIB_RAW_DEFLATE, data)
        rescue Zlib::Error
          # swallow this one too, so we can try some other fallback options
        end

        nil
      end

      #: (Integer, String) -> String
      def inflate_with_limit(window_bits, data)
        if RUBY_ENGINE == "jruby"
          inflate_with_limit_jruby(window_bits, data)
        else
          inflate_with_limit_streaming(window_bits, data)
        end
      end

      # With a block, zlib yields the output in small chunks instead of building
      # it all in memory, so we can stop as soon as it passes the limit
      #
      #: (Integer, String) -> String
      def inflate_with_limit_streaming(window_bits, data)
        zlib = Zlib::Inflate.new(window_bits)
        result = "".b
        zlib.inflate(data) do |chunk|
          result << chunk
          Filter.check_output_size!(result.bytesize, @max_bytes)
        end
        # when a truncated stream never reaches its end, zlib keeps the last
        # partial chunk buffered instead of yielding it
        result << zlib.flush_next_out.to_s unless zlib.finished?
        result
      end

      # JRuby yields the entire output of a block-form inflate as one chunk, so
      # instead feed zlib a small slice of input at a time and check the output
      # after each one. Deflate expands by at most ~1032x, so each slice adds at
      # most ~17MB.
      #
      #: (Integer, String) -> String
      def inflate_with_limit_jruby(window_bits, data)
        zlib = Zlib::Inflate.new(window_bits)
        result = "".b
        pos = 0
        while pos < data.bytesize
          result << zlib.inflate(data.byteslice(pos, INPUT_CHUNK_BYTES))
          Filter.check_output_size!(result.bytesize, @max_bytes)
          pos += INPUT_CHUNK_BYTES
        end
        result
      end
    end
  end
end

