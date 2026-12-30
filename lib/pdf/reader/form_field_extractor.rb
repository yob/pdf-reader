# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # Reads the fields of a document's interactive form (AcroForm). See PDF 32000-1:2008
    # section 12.7
    #
    class FormFieldExtractor # :nodoc:

      # Entries a field inherits from its parent when it doesn't set them itself. See PDF
      # 32000-1:2008 section 12.7.3.1, table 220
      INHERITED_KEYS = [:FT, :Ff, :V, :DV].freeze #: Array[Symbol]
      private_constant :INHERITED_KEYS

      #: (PDF::Reader::ObjectHash) -> void
      def initialize(objects)
        @objects = objects
        @widget_page_numbers = nil #: Hash[untyped, Integer] | nil
      end

      # The fields that hold values, in the order the form lists them
      #
      #: () -> Array[PDF::Reader::FormField]
      def form_fields
        root = @objects.deref_hash(@objects.trailer[:Root]) || {}
        form = @objects.deref_hash(root[:AcroForm]) || {}
        result = [] #: Array[PDF::Reader::FormField]
        seen = Set.new #: Set[untyped]
        (@objects.deref_array(form[:Fields]) || []).each do |ref|
          collect_form_fields(ref, nil, {}, seen, result, 1)
        end
        result
      end

      private

      # Add the field at ref to result, or the fields under it when it's a group. seen holds the
      # fields already visited, so a malformed form that loops back on itself can't recurse forever,
      # and depth counts the levels so a deep form can't exhaust the stack
      #
      #: (
      #|   untyped, String?, Hash[Symbol, untyped], Set[untyped], Array[PDF::Reader::FormField],
      #|   Integer
      #| ) -> void
      def collect_form_fields(ref, parent_name, inherited, seen, result, depth)
        field = @objects.deref_hash(ref)
        return if field.nil? || seen.include?(ref)
        if depth > MAX_TREE_DEPTH
          raise MalformedPDFError, "form fields nested more than #{MAX_TREE_DEPTH} deep"
        end

        seen << ref
        name = field_name(field, parent_name)
        attrs = inherited.merge(field.select { |key, _| INHERITED_KEYS.include?(key) })

        kids = @objects.deref_array(field[:Kids]) || []
        fields = child_fields(kids)
        if fields.empty?
          result << build_form_field(name.to_s, field, attrs, kids.empty? ? [ref] : kids)
        else
          fields.each { |kid| collect_form_fields(kid, name, attrs, seen, result, depth + 1) }
        end
      end

      # A field's Kids are either more fields, which have their own partial name (T), or the widget
      # annotations that show it on pages
      #
      #: (Array[untyped]) -> Array[untyped]
      def child_fields(kids)
        kids.select { |kid| (@objects.deref_hash(kid) || {}).key?(:T) }
      end

      # A field's fully qualified name joins its parents' partial names (T) and its own with dots.
      # Fields without a partial name take their parent's name
      #
      #: (Hash[Symbol, untyped], String?) -> String?
      def field_name(field, parent_name)
        partial = @objects.deref(field[:T])
        partial = partial.is_a?(String) ? EncodingUtils.string_to_utf8(partial) : nil
        parent_name ? [parent_name, partial].compact.join(".") : partial
      end

      # attrs holds the field's own and inherited entries. Options (Opt) aren't inherited, so
      # they come from field
      #
      #: (String, Hash[Symbol, untyped], Hash[Symbol, untyped], Array[untyped]) -> FormField
      def build_form_field(name, field, attrs, widgets)
        type = @objects.deref(attrs[:FT])
        page_numbers = widgets.map { |widget| widget_page_numbers[widget] }.compact.uniq.sort
        FormField.new(
          name,
          type.is_a?(Symbol) ? type : nil,
          form_value(attrs[:V]),
          form_value(attrs[:DV]),
          form_options(field[:Opt]),
          @objects.deref_integer(attrs[:Ff]) || 0,
          page_numbers
        )
      end

      # Each option is either text that's both its value and what's shown, or an array of its
      # value and the text shown (PDF 32000-1:2008 section 12.7.4.4, table 231)
      #
      #: (untyped) -> Hash[String, String]
      def form_options(opt)
        result = {} #: Hash[String, String]
        (@objects.deref_array(opt) || []).each do |item|
          item = @objects.deref(item)
          value, label = item.is_a?(::Array) ? item.map { |obj| @objects.deref(obj) } : [item, item]
          next unless value.is_a?(String) && label.is_a?(String)

          result[EncodingUtils.string_to_utf8(value)] = EncodingUtils.string_to_utf8(label)
        end
        result
      end

      # A field value can be text, a name, a text stream, or an array of those for a list with
      # more than one choice
      #
      #: (untyped) -> (String | Symbol | Array[String | Symbol] | nil)
      def form_value(value)
        value = @objects.deref(value)
        if value.is_a?(::Array)
          value.map { |item| form_value_item(item) }.compact
        else
          form_value_item(value)
        end
      end

      #: (untyped) -> (String | Symbol | nil)
      def form_value_item(value)
        value = @objects.deref(value)
        case value
        when String then EncodingUtils.string_to_utf8(value)
        when Symbol then value
        when PDF::Reader::Stream then EncodingUtils.string_to_utf8(value.unfiltered_data)
        end
      end

      # The page number each annotation appears on, counting from 1, keyed by the references in
      # each page's Annots
      #
      #: () -> Hash[untyped, Integer]
      def widget_page_numbers
        @widget_page_numbers ||= begin
          result = {} #: Hash[untyped, Integer]
          @objects.page_references.each_with_index do |page_ref, index|
            page = @objects.deref_hash(page_ref) || {}
            (@objects.deref_array(page[:Annots]) || []).each { |annot| result[annot] ||= index + 1 }
          end
          result
        end
      end

    end
  end
end
