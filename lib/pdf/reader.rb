# coding: utf-8
# typed: strict
# frozen_string_literal: true

################################################################################
#
# Copyright (C) 2006 Peter J Jones (pjones@pmade.com)
# Copyright (C) 2011 James Healy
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

require 'stringio'

module PDF
  ################################################################################
  # The Reader class serves as an entry point for parsing a PDF file.
  #
  # PDF is a page based file format. There is some data associated with the
  # document (metadata, bookmarks, etc) but all visible content is stored
  # under a Page object.
  #
  # In most use cases for extracting and examining the contents of a PDF it
  # makes sense to traverse the information using page based iteration.
  #
  # In addition to the documentation here, check out the
  # PDF::Reader::Page class.
  #
  # == File Metadata
  #
  #   reader = PDF::Reader.new("somefile.pdf")
  #
  #   puts reader.pdf_version
  #   puts reader.info
  #   puts reader.metadata
  #   puts reader.page_count
  #   puts reader.permissions.copy?
  #
  # == Iterating over page content
  #
  #   reader = PDF::Reader.new("somefile.pdf")
  #
  #   reader.pages.each do |page|
  #     puts page.fonts
  #     puts page.images
  #     puts page.text
  #   end
  #
  # == Extracting all text
  #
  #   reader = PDF::Reader.new("somefile.pdf")
  #
  #   reader.pages.map(&:text)
  #
  # == Extracting content from a single page
  #
  #   reader = PDF::Reader.new("somefile.pdf")
  #
  #   page = reader.page(1)
  #   puts page.fonts
  #   puts page.images
  #   puts page.text
  #
  # == Low level callbacks (ala current version of PDF::Reader)
  #
  #   reader = PDF::Reader.new("somefile.pdf")
  #
  #   page = reader.page(1)
  #   page.walk(receiver)
  #
  # == Encrypted Files
  #
  # Depending on the algorithm it may be possible to parse an encrypted file.
  # For standard PDF encryption you'll need the :password option
  #
  #   reader = PDF::Reader.new("somefile.pdf", :password => "apples")
  #
  class Reader

    # lowlevel hash-like access to all objects in the underlying PDF
    #: PDF::Reader::ObjectHash
    attr_reader :objects

    # creates a new document reader for the provided PDF.
    #
    # input can be an IO-ish object (StringIO, File, etc) containing a PDF
    # or a filename
    #
    #   reader = PDF::Reader.new("somefile.pdf")
    #
    #   File.open("somefile.pdf","rb") do |file|
    #     reader = PDF::Reader.new(file)
    #   end
    #
    # If the source file is encrypted you can provide a password for decrypting
    #
    #   reader = PDF::Reader.new("somefile.pdf", :password => "apples")
    #
    # Decoding a stream raises MalformedPDFError if its output would pass
    # 200MiB, so a small hostile file can't exhaust memory. Files with larger
    # streams, such as huge uncompressed images, can raise the limit
    #
    #   reader = PDF::Reader.new("somefile.pdf", :max_stream_bytes => 1024 * 1024 * 1024)
    #
    # Using this method directly is supported, but it's more common to use
    # `PDF::Reader.open`
    #
    #: (String | Tempfile | IO | StringIO, ?Hash[untyped, untyped]) -> void
    def initialize(input, opts = {})
      @cache   = PDF::Reader::ObjectCache.new #: PDF::Reader::ObjectCache
      opts.merge!(:cache => @cache)
      @objects = PDF::Reader::ObjectHash.new(input, opts) #: PDF::Reader::ObjectHash
      @page_count = nil #: Integer | nil
      @root = nil #: Hash[Symbol, untyped] | nil
      @named_destinations = nil #: Hash[String, PDF::Reader::Destination] | nil
      @outlines = nil #: Array[PDF::Reader::OutlineItem] | nil
      @page_numbers = nil #: Hash[untyped, Integer] | nil
    end

    # Return a Hash with some basic information about the PDF file
    #
    #: () -> Hash[untyped, untyped]?
    def info
      dict = @objects.deref_hash(@objects.trailer[:Info]) || {}
      EncodingUtils.obj_to_utf8(dict)
    end

    # Return a String with extra XML metadata provided by the author of the PDF file. Not
    # always present.
    #
    #: () -> String?
    def metadata
      stream = @objects.deref_stream(root[:Metadata])
      if stream.nil?
        nil
      else
        xml = stream.unfiltered_data
        xml.force_encoding("utf-8")
        xml
      end
    end

    # Return a Hash of the places in this PDF that links can jump to by name, like the
    # #glossary in http://example.com/file.pdf#glossary. Keys are the names as UTF-8 Strings,
    # values are PDF::Reader::Destination objects.
    #
    #: () -> Hash[String, PDF::Reader::Destination]
    def named_destinations
      @named_destinations ||= begin
        result = {} #: Hash[String, PDF::Reader::Destination]

        # PDF 1.1 kept destinations in a dictionary on the catalog
        (@objects.deref_hash(root[:Dests]) || {}).each do |name, value|
          dest = build_destination(value)
          result[name.to_s] = dest if dest
        end
        # PDF 1.2 and later keep them in a name tree
        names = @objects.deref_hash(root[:Names]) || {}
        each_name_tree_entry(names[:Dests], Set.new) do |name, value|
          name = EncodingUtils.string_to_utf8(name) if name.is_a?(String)
          dest = build_destination(value)
          result[name.to_s] = dest if dest
        end
        result
      end
    end

    # Return the document outline: the bookmarks that viewers show in a sidebar, often a table
    # of contents. Returns an Array of the top level PDF::Reader::OutlineItem objects, each with
    # its nested items in children. Empty when the PDF has no outline.
    #
    #: () -> Array[PDF::Reader::OutlineItem]
    def outlines
      @outlines ||= begin
        outline = @objects.deref_hash(root[:Outlines]) || {}
        outline_items(outline[:First], Set.new)
      end
    end

    # True when this PDF is encrypted. PDF::Reader decrypts it while reading, using the
    # :password option when the document needs one.
    #
    #: () -> bool
    def encrypted?
      @objects.encrypted?
    end

    # What this PDF allows a user to do with it, such as print or copy text. See
    # PDF::Reader::Permissions. Everything is allowed when the PDF isn't encrypted, or
    # its encryption doesn't record permissions.
    #
    #: () -> PDF::Reader::Permissions
    def permissions
      encrypt = @objects.deref_hash(@objects.trailer[:Encrypt]) || {}
      PDF::Reader::Permissions.new(
        @objects.deref_integer(encrypt[:P]),
        @objects.deref_integer(encrypt[:R])
      )
    end

    # To number of pages in this PDF
    #
    #: () -> Integer
    def page_count
      pages = @objects.deref_hash(root[:Pages])
      unless pages.kind_of?(::Hash)
        raise MalformedPDFError, "Pages structure is missing #{pages.class}"
      end
      @page_count ||= @objects.deref_integer(pages[:Count]) || 0
    end

    # The PDF version this file uses
    #
    #: () -> Float
    def pdf_version
      @objects.pdf_version
    end

    # syntactic sugar for opening a PDF file and the most common approach. Accepts the
    # same arguments as new().
    #
    #   PDF::Reader.open("somefile.pdf") do |reader|
    #     puts reader.pdf_version
    #   end
    #
    # or
    #
    #   PDF::Reader.open("somefile.pdf", :password => "apples") do |reader|
    #     puts reader.pdf_version
    #   end
    #
    #: (String | Tempfile | IO, ?Hash[untyped, untyped]) { (PDF::Reader) -> void } -> untyped
    def self.open(input, opts = {}, &block)
      yield PDF::Reader.new(input, opts)
    end

    # returns an array of PDF::Reader::Page objects, one for each
    # page in the source PDF.
    #
    #   reader = PDF::Reader.new("somefile.pdf")
    #
    #   reader.pages.each do |page|
    #     puts page.fonts
    #     puts page.rectangles
    #     puts page.text
    #   end
    #
    # See the docs for PDF::Reader::Page to read more about the
    # methods available on each page
    #
    #: () -> Array[PDF::Reader::Page]
    def pages
      return [] if page_count <= 0

      (1..self.page_count).map do |num|
        begin
          PDF::Reader::Page.new(@objects, num, :cache => @cache)
        rescue InvalidPageError
          raise MalformedPDFError, "Missing data for page: #{num}"
        end
      end
    end

    # returns a single PDF::Reader::Page for the specified page.
    # Use this instead of pages method when you need to access just a single
    # page
    #
    #   reader = PDF::Reader.new("somefile.pdf")
    #   page   = reader.page(10)
    #
    #   puts page.text
    #
    # See the docs for PDF::Reader::Page to read more about the
    # methods available on each page
    #
    #: (Integer) -> PDF::Reader::Page
    def page(num)
      num = num.to_i
      if num < 1 || num > self.page_count
        raise InvalidPageError, "Valid pages are 1 .. #{self.page_count}"
      end
      PDF::Reader::Page.new(@objects, num, :cache => @cache)
    end

    private

    #: () -> Hash[Symbol, untyped]
    def root
      @root ||= @objects.deref_hash(@objects.trailer[:Root]) || {}
    end

    # Yield each key and value in a name tree (PDF 32000-1:2008 section 7.9.6). seen holds the
    # nodes already visited, so a malformed tree that loops back on itself can't recurse forever
    #
    #: (untyped, Set[untyped]) { (untyped, untyped) -> void } -> void
    def each_name_tree_entry(node, seen, &block)
      return if node.nil? || seen.include?(node)

      seen << node if node.is_a?(PDF::Reader::Reference)
      dict = @objects.deref_hash(node) || {}
      (@objects.deref_array(dict[:Kids]) || []).each do |kid|
        each_name_tree_entry(kid, seen, &block)
      end
      (@objects.deref_array(dict[:Names]) || []).each_slice(2) do |name, value|
        yield @objects.deref(name), value
      end
    end

    # Build the items in one level of the outline, starting at first and following each item's
    # Next. seen holds the items already built, so a malformed outline that loops back on itself
    # can't recurse forever
    #
    #: (untyped, Set[untyped]) -> Array[PDF::Reader::OutlineItem]
    def outline_items(first, seen)
      items = [] #: Array[PDF::Reader::OutlineItem]
      ref = first
      while ref && !seen.include?(ref)
        seen << ref
        item = @objects.deref_hash(ref) || {}
        title = @objects.deref(item[:Title])
        title = title.is_a?(String) ? EncodingUtils.string_to_utf8(title) : ""
        children = outline_items(item[:First], seen)
        items << OutlineItem.new(title, outline_destination(item), children)
        ref = item[:Next]
      end
      items
    end

    # An outline item links with either a Dest entry or a GoTo action. Either one holds a
    # destination array, or the name of a named destination (PDF 32000-1:2008 section 12.3.3)
    #
    #: (Hash[Symbol, untyped]) -> PDF::Reader::Destination?
    def outline_destination(item)
      target = item[:Dest]
      if target.nil?
        action = @objects.deref_hash(item[:A])
        target = action[:D] if action && action[:S] == :GoTo
      end
      target = @objects.deref(target)

      case target
      when String then named_destinations[EncodingUtils.string_to_utf8(target)]
      when Symbol then named_destinations[target.to_s]
      else build_destination(target)
      end
    end

    # The page number of each page object in the document, counting from 1
    #
    #: () -> Hash[untyped, Integer]
    def page_numbers
      @page_numbers ||= begin
        result = {} #: Hash[untyped, Integer]
        @objects.page_references.each_with_index { |ref, index| result[ref] = index + 1 }
        result
      end
    end

    # A destination is an array like [page /XYZ left top zoom], or a dictionary with that
    # array in its D entry (PDF 32000-1:2008 section 12.3.2.2). Returns nil for anything else
    #
    #: (untyped) -> PDF::Reader::Destination?
    def build_destination(value)
      dest = @objects.deref(value)
      dest = @objects.deref(dest[:D]) if dest.is_a?(::Hash)
      return unless dest.is_a?(::Array)

      page, type, *args = dest.map { |obj| @objects.deref(obj) }
      x, y = case type
             when :XYZ then [args[0], args[1]]
             when :FitH, :FitBH then [nil, args[0]]
             when :FitV, :FitBV then [args[0], nil]
             when :FitR then [args[0], args[3]]
             end
      x = nil unless x.is_a?(Numeric)
      y = nil unless y.is_a?(Numeric)
      # the type is required, but when it's missing, go to the page and keep the current view
      type = :XYZ unless type.is_a?(Symbol)

      # Destinations in this document should name their page with a reference, but some
      # producers use a 0-based page index, as destinations in other files do
      page_number = if page.is_a?(Integer)
                      page + 1 if page >= 0 && page < page_numbers.size
                    else
                      page_numbers[dest[0]]
                    end

      PDF::Reader::Destination.new(page_number, type, x, y)
    end

  end
end
################################################################################

require 'pdf/reader/resources'
require 'pdf/reader/advanced_text_run_filter'
require 'pdf/reader/buffer'
require 'pdf/reader/bounding_rectangle_runs_filter'
require 'pdf/reader/overlapping_runs_filter'
require 'pdf/reader/zero_width_runs_filter'
require 'pdf/reader/cid_widths'
require 'pdf/reader/cmap'
require 'pdf/reader/encoding'
require 'pdf/reader/encoding_utils'
require 'pdf/reader/error'
require 'pdf/reader/filter'
require 'pdf/reader/filter/ascii85'
require 'pdf/reader/filter/ascii_hex'
require 'pdf/reader/filter/depredict'
require 'pdf/reader/filter/flate'
require 'pdf/reader/filter/lzw'
require 'pdf/reader/filter/null'
require 'pdf/reader/filter/run_length'
require 'pdf/reader/font'
require 'pdf/reader/font_descriptor'
require 'pdf/reader/form_xobject'
require 'pdf/reader/glyph_hash'
require 'pdf/reader/lzw'
require 'pdf/reader/object_cache'
require 'pdf/reader/object_hash'
require 'pdf/reader/object_stream'
require 'pdf/reader/pages_strategy'
require 'pdf/reader/parser'
require 'pdf/reader/destination'
require 'pdf/reader/outline_item'
require 'pdf/reader/permissions'
require 'pdf/reader/point'
require 'pdf/reader/print_receiver'
require 'pdf/reader/rectangle'
require 'pdf/reader/reference'
require 'pdf/reader/register_receiver'
require 'pdf/reader/no_text_filter'
require 'pdf/reader/null_security_handler'
require 'pdf/reader/security_handler_factory'
require 'pdf/reader/standard_key_builder'
require 'pdf/reader/key_builder_v5'
require 'pdf/reader/aes_v2_security_handler'
require 'pdf/reader/aes_v3_security_handler'
require 'pdf/reader/rc4'
require 'pdf/reader/rc4_security_handler'
require 'pdf/reader/unimplemented_security_handler'
require 'pdf/reader/stream'
require 'pdf/reader/text_run'
require 'pdf/reader/text_region'
require 'pdf/reader/type_check'
require 'pdf/reader/page_state'
require 'pdf/reader/page_text_receiver'
require 'pdf/reader/token'
require 'pdf/reader/xref'
require 'pdf/reader/page'
require 'pdf/reader/validating_receiver'

