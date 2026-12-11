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
        data = "<~#{data}" unless data.to_s[0,2] == "<~"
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
    end
  end
end
