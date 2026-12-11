# coding: utf-8
# typed: strict
# frozen_string_literal: true

################################################################################
#
# Copyright (C) 2006 Peter J Jones (pjones@pmade.com)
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
  ################################################################################
  # Various parts of a PDF file can be passed through a filter before being stored to provide
  # support for features like compression and encryption. This class is for decoding that
  # content.
  #
  module Filter # :nodoc:

    # A small hostile file can decompress to gigabytes, so filters that can
    # expand their input stop once their output passes this size.
    MAX_OUTPUT_BYTES = 200 * 1024 * 1024 #: Integer

    #: (String) -> void
    def self.check_output_size!(data)
      if data.bytesize > MAX_OUTPUT_BYTES
        raise MalformedPDFError, "Decoded stream is larger than #{MAX_OUTPUT_BYTES} bytes"
      end
    end

    ################################################################################
    # creates a new filter for decoding content.
    #
    # Filters that are only used to encode image data are accepted, but the data is
    # returned untouched. At this stage PDF::Reader has no need to decode images.
    #
    #: (Symbol, ?Hash[untyped, untyped]) -> untyped
    def self.with(name, options = {})
      case name
      when :ASCII85Decode, :A85   then PDF::Reader::Filter::Ascii85.new(options)
      when :ASCIIHexDecode, :AHx  then PDF::Reader::Filter::AsciiHex.new(options)
      when :CCITTFaxDecode, :CCF  then PDF::Reader::Filter::Null.new(options)
      when :DCTDecode, :DCT       then PDF::Reader::Filter::Null.new(options)
      when :FlateDecode, :Fl      then PDF::Reader::Filter::Flate.new(options)
      when :JBIG2Decode           then PDF::Reader::Filter::Null.new(options)
      when :JPXDecode             then PDF::Reader::Filter::Null.new(options)
      when :LZWDecode, :LZW       then PDF::Reader::Filter::Lzw.new(options)
      when :RunLengthDecode, :RL  then PDF::Reader::Filter::RunLength.new(options)
      else
        raise UnsupportedFeatureError, "Unknown filter: #{name}"
      end
    end
  end
end
