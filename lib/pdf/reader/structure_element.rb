# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # One element in a tagged PDF's structure tree, like a heading, paragraph, list,
    # table or figure. See PDF 32000-1:2008 section 14.7.4.
    #
    class StructureElement

      # The element's structure type after role mapping, like :H1, :P, :Table or
      # :Figure. nil when the element doesn't declare one
      #
      #: Symbol?
      attr_reader :type

      # Alternate text that describes the element, as UTF-8. nil when it has none
      #
      #: String?
      attr_reader :alt_text

      # Text that should be spoken or extracted instead of the element's content, as
      # UTF-8. nil when it has none
      #
      #: String?
      attr_reader :actual_text

      # The element's natural language, like "en-AU". nil when the element doesn't
      # override the document language (see PDF::Reader#language)
      #
      #: String?
      attr_reader :language

      # The elements nested under this one, in order
      #
      #: Array[PDF::Reader::StructureElement]
      attr_reader :children

      # The page this element's marked content appears on. nil when the element spans
      # multiple pages or has no marked content
      #
      #: PDF::Reader::Page?
      attr_reader :page

      #: (
      #|   Symbol?,
      #|   String?,
      #|   String?,
      #|   String?,
      #|   Array[PDF::Reader::StructureElement],
      #|   PDF::Reader::Page?
      #| ) -> void
      def initialize(type, alt_text, actual_text, language, children, page)
        @type = type
        @alt_text = alt_text
        @actual_text = actual_text
        @language = language
        @children = children
        @page = page
      end

    end
  end
end
