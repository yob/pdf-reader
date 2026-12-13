# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # One entry in a PDF's outline, the bookmarks that viewers show in a sidebar. See
    # PDF 32000-1:2008 section 12.3.3.
    #
    class OutlineItem

      # The text shown for this entry, as UTF-8
      #
      #: String
      attr_reader :title

      # Where clicking this entry goes. nil when the entry has no link, or links to
      # something other than a place in this document, like a URL
      #
      #: PDF::Reader::Destination?
      attr_reader :destination

      # The entries nested under this one, in order
      #
      #: Array[PDF::Reader::OutlineItem]
      attr_reader :children

      #: (String, PDF::Reader::Destination?, Array[PDF::Reader::OutlineItem]) -> void
      def initialize(title, destination, children)
        @title = title
        @destination = destination
        @children = children
      end

    end
  end
end
