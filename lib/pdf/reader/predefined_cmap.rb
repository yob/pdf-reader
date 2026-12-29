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

  # Builds the predefined CMaps a Type0 font can name as its Encoding (PDF 32000-1:2008
  # section 9.7.5.2). We don't ship Adobe's code to CID mappings yet, so they all read 2 byte
  # codes, only Identity-H and Identity-V map them to CIDs, and only the Unicode ones say which
  # character each code draws (#735)
  #
  class PredefinedCMap # :nodoc:

    # The predefined Unicode CMaps, like UniJIS-UCS2-H or UniGB-UTF16-V, use UTF-16BE codes, so
    # each 2 byte code is the character it draws
    UNICODE_NAME = /\AUni[A-Za-z0-9]+-(UCS2|UTF16)(-HW)?-[HV]\z/ #: Regexp

    # The predefined CMap with this name. A Type0 font with no Encoding gets Identity's code
    # to CID mapping, without decoding codes as Unicode.
    #
    #: (Symbol | nil) -> PDF::Reader::CMap
    def self.for(name)
      identity = name == :"Identity-H" || name == :"Identity-V"
      cmap = CMap.new
      cmap.add_codespace("\x00\x00".b, "\xFF\xFF".b)
      cmap.add_cidrange(0x0000, 0xFFFF, 0) if name.nil? || identity
      if identity || name.to_s =~ UNICODE_NAME
        # Identity-H and Identity-V codes are CIDs, but we've always read them as codepoints
        cmap.add_bfrange(0x0000, 0xFFFF, [0])
      end
      cmap.finish
    end
  end
end
