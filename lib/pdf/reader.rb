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
  #   puts reader.language
  #   puts reader.form_fields.map(&:name)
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
  # For standard PDF encryption you'll need the :password option. The password
  # should be valid UTF8.
  #
  #   reader = PDF::Reader.new("somefile.pdf", :password => "apples")
  #
  class Reader

    # Page trees, name trees, number trees, form fields and outlines are walked recursively, so a
    # crafted file with a long chain of nested nodes would exhaust the stack. Real files nest a
    # few levels at most.
    MAX_TREE_DEPTH = 256 #: Integer

    # a malformed structure tree can't nest deeper than this, so recursion in
    # structure_tree can't exhaust the stack
    MAX_STRUCTURE_DEPTH = 100 #: Integer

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
      @destinations = DestinationResolver.new(@objects) #: PDF::Reader::DestinationResolver
      @page_labels = PageLabelResolver.new(@objects) #: PDF::Reader::PageLabelResolver
      @outlines = nil #: Array[PDF::Reader::OutlineItem] | nil
      @form_fields = nil #: Array[PDF::Reader::FormField] | nil
      @structure_tree = nil #: Array[PDF::Reader::StructureElement] | nil
    end

    # Return a Hash with some basic information about the PDF file
    #
    #: () -> Hash[untyped, untyped]?
    def info
      dict = @objects.deref_hash(@objects.trailer[:Info]) || {}
      # the values can be indirect objects, like in PDFs made on macOS 10.14 and older
      dict = Hash[dict.map { |key, value| [key, @objects.deref(value)] }]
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
      @destinations.named_destinations
    end

    # Return the document outline: the bookmarks that viewers show in a sidebar, often a table
    # of contents. Returns an Array of the top level PDF::Reader::OutlineItem objects, each with
    # its nested items in children. Empty when the PDF has no outline.
    #
    #: () -> Array[PDF::Reader::OutlineItem]
    def outlines
      @outlines ||= begin
        outline = @objects.deref_hash(root[:Outlines]) || {}
        outline_items(outline[:First], Set.new, 1)
      end
    end

    # Return the fields of this PDF's interactive form, like the text boxes and checkboxes of a
    # fillable form, with the values someone entered. Returns an Array of PDF::Reader::FormField
    # objects, in the order the form lists them. Empty when the PDF has no form.
    #
    # Fields can be grouped under parent fields, like address.street and address.city. Only the
    # fields that hold values are returned, not the groups.
    #
    # XFA forms aren't supported, but most PDFs that use them include the same fields as an
    # ordinary form too.
    #
    #: () -> Array[PDF::Reader::FormField]
    def form_fields
      @form_fields ||= FormFieldExtractor.new(@objects).form_fields
    end

    # True when this PDF is tagged: it describes its logical structure, like headings,
    # paragraphs and tables, and its reading order, which makes it accessible. See PDF
    # 32000-1:2008 section 14.7.
    #
    #: () -> bool
    def tagged?
      mark_info = @objects.deref_hash(root[:MarkInfo]) || {}
      @objects.deref(mark_info[:Marked]) == true
    end

    # The natural language of this PDF's text as a UTF-8 String, like "en-AU". nil when the PDF
    # doesn't say. See PDF 32000-1:2008 section 14.9.2.
    #
    #: () -> String?
    def language
      lang = @objects.deref(root[:Lang])
      return unless lang.is_a?(String)

      # an empty string means the language is unknown
      lang = EncodingUtils.string_to_utf8(lang)
      lang.empty? ? nil : lang
    end

    # Return the structure tree of a tagged PDF: the logical structure, like headings,
    # paragraphs, lists, tables and figures, that describes the document's content and
    # reading order. See PDF 32000-1:2008 section 14.7.2.
    #
    # Returns an Array of the top level PDF::Reader::StructureElement objects, each
    # with its type mapped to a standard structure type via the document's role map,
    # and its nested elements in children. Empty when the PDF has no structure tree.
    # Linking elements to the text they describe on each page isn't supported yet.
    #
    #: () -> Array[PDF::Reader::StructureElement]
    def structure_tree
      @structure_tree ||= begin
        tree_root = @objects.deref_hash(root[:StructTreeRoot]) || {}
        role_map = @objects.deref_hash(tree_root[:RoleMap]) || {}
        structure_elements(tree_root[:K], role_map, Set.new, 0)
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
          PDF::Reader::Page.new(
            @objects, num, :cache => @cache, :destinations => @destinations,
            :page_labels => @page_labels
          )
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
      PDF::Reader::Page.new(
        @objects, num, :cache => @cache, :destinations => @destinations,
        :page_labels => @page_labels
      )
    end

    private

    #: () -> Hash[Symbol, untyped]
    def root
      @root ||= @objects.deref_hash(@objects.trailer[:Root]) || {}
    end

    # Build the items in one level of the outline, starting at first and following each item's
    # Next. seen holds the items already built, so a malformed outline that loops back on itself
    # can't recurse forever, and depth counts the levels so a deep one can't exhaust the stack
    #
    #: (untyped, Set[untyped], Integer) -> Array[PDF::Reader::OutlineItem]
    def outline_items(first, seen, depth)
      if first && depth > MAX_TREE_DEPTH
        raise MalformedPDFError, "outline nested more than #{MAX_TREE_DEPTH} deep"
      end

      items = [] #: Array[PDF::Reader::OutlineItem]
      ref = first
      while ref && !seen.include?(ref)
        seen << ref
        item = @objects.deref_hash(ref) || {}
        title = @objects.deref(item[:Title])
        title = title.is_a?(String) ? EncodingUtils.string_to_utf8(title) : ""
        children = outline_items(item[:First], seen, depth + 1)
        items << OutlineItem.new(title, @destinations.destination_for(item), children)
        ref = item[:Next]
      end
      items
    end

    # Build the structure elements nested under a K entry. K mixes elements with
    # marked-content items (MCR and OBJR dicts, or bare MCID integers), which point at
    # page content instead of holding elements. seen holds element references already
    # built, so a malformed tree that loops back on itself can't recurse forever
    #
    #: (
    #|   untyped,
    #|   Hash[Symbol, untyped],
    #|   Set[untyped],
    #|   Integer
    #| ) -> Array[PDF::Reader::StructureElement]
    def structure_elements(k, role_map, seen, depth)
      return [] if depth >= MAX_STRUCTURE_DEPTH

      items = @objects.deref(k)
      items = [items] unless items.is_a?(Array)
      items.each_with_object([]) do |item, elements|
        dict = @objects.deref(item)
        next unless dict.is_a?(Hash) && dict[:Type] != :MCR && dict[:Type] != :OBJR

        ref = item.is_a?(PDF::Reader::Reference) ? item : nil
        next if ref && !seen.add?(ref)

        elements << build_structure_element(dict, role_map, seen, depth)
      end
    end

    #: (
    #|   Hash[Symbol, untyped],
    #|   Hash[Symbol, untyped],
    #|   Set[untyped],
    #|   Integer
    #| ) -> PDF::Reader::StructureElement
    def build_structure_element(dict, role_map, seen, depth)
      element_roles = @objects.deref(dict[:RoleMap])
      role_map = role_map.merge(element_roles) if element_roles.is_a?(Hash)

      children = structure_elements(dict[:K], role_map, seen, depth + 1)
      pagenum = structure_element_page(dict, children)

      StructureElement.new(
        structure_role(@objects.deref(dict[:S]), role_map),
        structure_text(dict[:Alt]),
        structure_text(dict[:ActualText]),
        structure_text(dict[:Lang]),
        children,
        pagenum && pagenum <= page_count ? page(pagenum) : nil
      )
    end

    # Resolve an element's S entry to a standard structure type, following the role
    # map. Malformed files can chain or loop custom types, so follow at most as many
    # hops as there are role map entries
    #
    #: (untyped, Hash[Symbol, untyped]) -> Symbol?
    def structure_role(name, role_map)
      hops = 0
      while hops < role_map.size && role_map[name].is_a?(Symbol)
        name = role_map[name]
        hops += 1
      end
      name.is_a?(Symbol) ? name : nil
    end

    # The page number a structure element belongs to: its Pg when it has one, else the
    # single page shared by the marked-content items and elements nested under it.
    # nil when the element spans multiple pages or has no marked content
    #
    #: (Hash[Symbol, untyped], Array[PDF::Reader::StructureElement]) -> Integer?
    def structure_element_page(dict, children)
      numbers = [page_number_for(dict[:Pg])]
      items = @objects.deref(dict[:K])
      items = [items] unless items.is_a?(Array)
      items.each do |item|
        item_dict = @objects.deref(item)
        if item_dict.is_a?(Hash) && (item_dict[:Type] == :MCR || item_dict[:Type] == :OBJR)
          numbers << page_number_for(item_dict[:Pg])
        end
      end
      children.each do |child|
        child_page = child.page
        numbers << child_page.number if child_page
      end
      numbers = numbers.compact.uniq
      numbers.length == 1 ? numbers.first : nil
    end

    # The 1-based page number a Pg entry points to, resolved by matching it against
    # the page objects the document's page tree lists. nil when it matches no page
    #
    #: (untyped) -> Integer?
    def page_number_for(pg)
      target = @objects.deref(pg)
      return unless target.is_a?(Hash)

      index = @objects.page_references.index do |ref|
        @objects.deref(ref).equal?(target)
      end
      index && index + 1
    end

    # A structure element's text entries are text strings; convert to UTF-8 like the
    # document Lang, and treat anything else as absent
    #
    #: (untyped) -> String?
    def structure_text(value)
      value = @objects.deref(value)
      return unless value.is_a?(String)

      text = EncodingUtils.string_to_utf8(value)
      text.empty? ? nil : text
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
require 'pdf/reader/text_run_merger'
require 'pdf/reader/cid_widths'
require 'pdf/reader/cmap'
require 'pdf/reader/cmap_parser'
require 'pdf/reader/disjoint_set'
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
require 'pdf/reader/form_field'
require 'pdf/reader/form_field_extractor'
require 'pdf/reader/form_xobject'
require 'pdf/reader/glyph_hash'
require 'pdf/reader/lzw'
require 'pdf/reader/object_cache'
require 'pdf/reader/object_hash'
require 'pdf/reader/object_stream'
require 'pdf/reader/page_label_resolver'
require 'pdf/reader/pages_strategy'
require 'pdf/reader/paragraph'
require 'pdf/reader/parser'
require 'pdf/reader/annotation'
require 'pdf/reader/destination'
require 'pdf/reader/destination_resolver'
require 'pdf/reader/outline_item'
require 'pdf/reader/structure_element'
require 'pdf/reader/permissions'
require 'pdf/reader/point'
require 'pdf/reader/predefined_cmap'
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

