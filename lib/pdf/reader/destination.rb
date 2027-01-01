# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # A place in the document that links, bookmarks and named destinations jump to: a page,
    # and how a viewer should show it. See PDF 32000-1:2008 section 12.3.2.
    #
    class Destination

      # The page the destination is on, counting from 1. nil when the destination doesn't
      # point to a page in this document
      #
      #: Integer?
      attr_reader :page_number

      # How a viewer should display the page, like :XYZ (go to a position), :Fit (fit the
      # whole page in the window) or :FitH (fit the page width). :XYZ with no x or y when the
      # destination doesn't give a type, which means go to the page and keep the current view
      #
      #: Symbol
      attr_reader :type

      # The left edge of the page to show at the left of the window, in PDF coordinates. nil
      # for types that don't give one, like :Fit or :FitH, and when the destination leaves it
      # unchanged
      #
      #: Numeric?
      attr_reader :x

      # The top edge of the page to show at the top of the window, in PDF coordinates. nil for
      # types that don't give one, like :Fit or :FitV, and when the destination leaves it
      # unchanged
      #
      #: Numeric?
      attr_reader :y

      #: (Integer?, Symbol, Numeric?, Numeric?) -> void
      def initialize(page_number, type, x, y)
        @page_number = page_number
        @type = type
        @x = x
        @y = y
      end

      #: (untyped) -> bool
      def ==(other)
        return false unless other.is_a?(Destination)

        !!([page_number, type, x, y] == [other.page_number, other.type, other.x, other.y])
      end

      #: (untyped) -> bool
      def eql?(other)
        other.is_a?(Destination) &&
          [page_number, type, x, y].eql?([other.page_number, other.type, other.x, other.y])
      end

      #: () -> Integer
      def hash
        [self.class, page_number, type, x, y].hash
      end

    end
  end
end
