# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # Finds where bookmarks and links in a document point to. Builds the document's named
    # destinations once, so the reader and each of its pages can share them
    #
    class DestinationResolver # :nodoc:

      #: (PDF::Reader::ObjectHash) -> void
      def initialize(objects)
        @objects = objects
        @named_destinations = nil #: Hash[String, PDF::Reader::Destination] | nil
        @page_numbers = nil #: Hash[untyped, Integer] | nil
      end

      # The places in the document that links can jump to by name. Keys are the names as UTF-8
      # Strings
      #
      #: () -> Hash[String, PDF::Reader::Destination]
      def named_destinations
        @named_destinations ||= begin
          result = {} #: Hash[String, PDF::Reader::Destination]
          root = @objects.deref_hash(@objects.trailer[:Root]) || {}

          # PDF 1.1 kept destinations in a dictionary on the catalog
          (@objects.deref_hash(root[:Dests]) || {}).each do |name, value|
            dest = build_destination(value)
            result[name.to_s] = dest if dest
          end
          # PDF 1.2 and later keep them in a name tree
          names = @objects.deref_hash(root[:Names]) || {}
          each_name_tree_entry(names[:Dests], Set.new, 1) do |name, value|
            name = EncodingUtils.string_to_utf8(name) if name.is_a?(String)
            dest = build_destination(value)
            result[name.to_s] = dest if dest
          end
          result
        end
      end

      # Outline items and link annotations link with either a Dest entry or a GoTo action. Either
      # one holds a destination array, or the name of a named destination (PDF 32000-1:2008
      # sections 12.3.3 and 12.5.6.5). Returns nil when dict links to anything else
      #
      #: (Hash[Symbol, untyped]) -> PDF::Reader::Destination?
      def destination_for(dict)
        target = dict[:Dest]
        if target.nil?
          action = @objects.deref_hash(dict[:A])
          target = action[:D] if action && action[:S] == :GoTo
        end
        target = @objects.deref(target)

        case target
        when String then named_destinations[EncodingUtils.string_to_utf8(target)]
        when Symbol then named_destinations[target.to_s]
        else build_destination(target)
        end
      end

      private

      # Yield each key and value in a name tree (PDF 32000-1:2008 section 7.9.6). seen holds the
      # nodes already visited, so a malformed tree that loops back on itself can't recurse forever,
      # and depth counts the levels so a deep tree can't exhaust the stack
      #
      #: (untyped, Set[untyped], Integer) { (untyped, untyped) -> void } -> void
      def each_name_tree_entry(node, seen, depth, &block)
        return if node.nil? || seen.include?(node)
        if depth > MAX_TREE_DEPTH
          raise MalformedPDFError, "name tree nested more than #{MAX_TREE_DEPTH} deep"
        end

        seen << node if node.is_a?(PDF::Reader::Reference)
        dict = @objects.deref_hash(node) || {}
        (@objects.deref_array(dict[:Kids]) || []).each do |kid|
          each_name_tree_entry(kid, seen, depth + 1, &block)
        end
        (@objects.deref_array(dict[:Names]) || []).each_slice(2) do |name, value|
          yield @objects.deref(name), value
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
end
