# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # A simple class used by PDF::Reader::Page.paragraphs to represent a paragraph of text
    # and its origin.
    class Paragraph

      #: String
      attr_reader :text

      #: PDF::Reader::Point
      attr_reader :origin

      #: (String, PDF::Reader::Point) -> void
      def initialize(text, origin)
        @text = text
        @origin = origin
      end
    end
  end
end
