# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # Works out the label a viewer shows for each page, like "iv" or "A-3", from the document's
    # PageLabels number tree (PDF 32000-1:2008 section 12.4.2). Builds the labels once, so the
    # reader and each of its pages can share them
    #
    class PageLabelResolver # :nodoc:

      ROMAN_NUMERALS = {
        1000 => "M", 900 => "CM", 500 => "D", 400 => "CD", 100 => "C", 90 => "XC",
        50 => "L", 40 => "XL", 10 => "X", 9 => "IX", 5 => "V", 4 => "IV", 1 => "I"
      }.freeze #: Hash[Integer, String]
      private_constant :ROMAN_NUMERALS

      #: (PDF::Reader::ObjectHash) -> void
      def initialize(objects)
        @objects = objects
        @labels = nil #: Array[String] | nil
        @built = false #: bool
      end

      # The label of each page, in page order. nil when the document has no page labels
      #
      #: () -> Array[String]?
      def labels
        return @labels if @built

        @built = true
        root = @objects.deref_hash(@objects.trailer[:Root]) || {}
        return if root[:PageLabels].nil?

        ranges = {} #: Hash[Integer, Hash[Symbol, untyped]]
        each_number_tree_entry(root[:PageLabels], Set.new, 1) do |index, value|
          dict = @objects.deref_hash(value)
          ranges[index] = dict if index.is_a?(Integer) && index >= 0 && dict
        end
        @labels = build_labels(ranges.sort.to_h)
      end

      private

      # Pages before the first range, which a valid file doesn't have, keep their page number
      #
      #: (Hash[Integer, Hash[Symbol, untyped]]) -> Array[String]
      def build_labels(ranges)
        starts = ranges.keys
        (0...@objects.page_references.size).map do |index|
          start = starts.reverse.find { |key| key <= index }
          next (index + 1).to_s if start.nil?

          range = ranges.fetch(start)
          first = @objects.deref_integer(range[:St]) || 1
          label(range, first + index - start)
        end
      end

      #: (Hash[Symbol, untyped], Integer) -> String
      def label(range, number)
        prefix = @objects.deref(range[:P])
        prefix = prefix.is_a?(String) ? EncodingUtils.string_to_utf8(prefix) : ""
        prefix + case @objects.deref(range[:S])
                 when :D then number.to_s
                 when :R then roman(number)
                 when :r then roman(number).downcase
                 when :A then letters(number)
                 when :a then letters(number).downcase
                 else ""
                 end
      end

      #: (Integer) -> String
      def roman(number)
        ROMAN_NUMERALS.map { |value, numeral|
          count, number = number.divmod(value)
          numeral * count
        }.join
      end

      # A to Z for the first 26, then AA to ZZ, then AAA to ZZZ, and so on
      #
      #: (Integer) -> String
      def letters(number)
        return "" if number < 1

        letter = (("A".ord) + (number - 1) % 26).chr
        letter * ((number - 1) / 26 + 1)
      end

      # Yield each key and value in a number tree (PDF 32000-1:2008 section 7.9.7). seen holds the
      # nodes already visited, so a malformed tree that loops back on itself can't recurse forever,
      # and depth counts the levels so a deep tree can't exhaust the stack
      #
      #: (untyped, Set[untyped], Integer) { (untyped, untyped) -> void } -> void
      def each_number_tree_entry(node, seen, depth, &block)
        return if node.nil? || seen.include?(node)
        if depth > MAX_TREE_DEPTH
          raise MalformedPDFError, "number tree nested more than #{MAX_TREE_DEPTH} deep"
        end

        seen << node if node.is_a?(PDF::Reader::Reference)
        dict = @objects.deref_hash(node) || {}
        (@objects.deref_array(dict[:Kids]) || []).each do |kid|
          each_number_tree_entry(kid, seen, depth + 1, &block)
        end
        (@objects.deref_array(dict[:Nums]) || []).each_slice(2) do |key, value|
          yield @objects.deref(key), value
        end
      end

    end
  end
end
