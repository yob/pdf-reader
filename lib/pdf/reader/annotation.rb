# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # Something placed on a page on top of its content, like a link, a comment or a form field.
    # See PDF 32000-1:2008 section 12.5.
    #
    class Annotation

      # The kind of annotation, like :Link, :Text (a comment), :Highlight or :Widget (a form
      # field)
      #
      #: Symbol
      attr_reader :subtype

      # Where the annotation sits on the page. Uses the same coordinates as Page#runs, so on a
      # rotated page it lines up with the text under it
      #
      #: PDF::Reader::Rectangle
      attr_reader :rect

      # The annotation's text as UTF-8, like the body of a comment. nil when it has none
      #
      #: String?
      attr_reader :contents

      # The URL a link opens. nil when the annotation doesn't open a URL
      #
      #: String?
      attr_reader :uri

      # The place in this document that a link jumps to. nil when the annotation doesn't jump
      # to a place in this document
      #
      #: PDF::Reader::Destination?
      attr_reader :destination

      #: (Symbol, PDF::Reader::Rectangle, String?, String?, PDF::Reader::Destination?) -> void
      def initialize(subtype, rect, contents, uri, destination)
        @subtype = subtype
        @rect = rect
        @contents = contents
        @uri = uri
        @destination = destination
      end

    end
  end
end
