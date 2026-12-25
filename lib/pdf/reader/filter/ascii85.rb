# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'ascii85'

class PDF::Reader
  module Filter # :nodoc:
    # implementation of the Ascii85 filter
    class Ascii85

      #: (?Hash[untyped, untyped], ?Integer) -> void
      def initialize(options = {}, max_bytes = Filter::MAX_OUTPUT_BYTES)
        @options = options
        @max_bytes = max_bytes
      end

      ################################################################################
      # Decode the specified data using the Ascii85 algorithm. Relies on the AScii85
      # rubygem.
      #
      #: (String) -> String
      def filter(data)
        data = add_delimiters(data)
        # each "z" decodes to 4 bytes and every other 5 characters to 4 bytes,
        # so this bounds the output size without decoding it
        z_count = data.count("z")
        Filter.check_output_size!(z_count * 4 + (data.bytesize - z_count) * 4 / 5, @max_bytes)

        if defined?(::Ascii85Native)
          ::Ascii85Native::decode(data)
        else
          ::Ascii85::decode(data)
        end
      rescue Exception => e
        # Oops, there was a problem decoding the stream
        raise MalformedPDFError,
          "Error occured while decoding an ASCII85 stream (#{e.class.to_s}: #{e.to_s})"
      end

      private

      # The rubygem returns an empty string unless the data is wrapped in <~ and ~>. In a PDF the
      # <~ is usually missing, and some files don't have a complete ~> either.
      #
      # A ~ can't be part of the encoded data, so the first one after the <~ is where the data ends.
      #
      #: (String) -> String
      def add_delimiters(data)
        encoded = data.b.sub(/\A[\0\s]*<~/n, "")
        "<~#{encoded[/\A[^~]*/n]}~>"
      end
    end
  end
end
