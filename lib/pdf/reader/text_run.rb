# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # A value object that represents one or more consecutive characters on a page.
  class TextRun
    include Comparable

    #: Numeric
    attr_reader :width

    #: Numeric
    attr_reader :font_size

    #: String
    attr_reader :text

    # the text rendering mode (set with Tr) the run was drawn in. See PDF 32000-1:2008 section
    # 9.3.6 for the modes
    #
    #: Integer
    attr_reader :rendering_mode

    alias :to_s :text

    # text rendering modes that paint nothing: 3 is invisible, and 7 only adds the text to the
    # clipping path
    INVISIBLE_RENDERING_MODES = [3, 7].freeze #: Array[Integer]

    #: (Numeric, Numeric, Numeric, Numeric, String, ?Integer) -> void
    def initialize(x, y, width, font_size, text, rendering_mode = 0)
      # page layout assumes every run extends right and up from its origin (#676)
      raise ArgumentError, "width can't be negative (#{width})" if width < 0
      raise ArgumentError, "font_size can't be negative (#{font_size})" if font_size < 0

      @x = x #: Numeric
      @y = y #: Numeric
      @width = width
      @font_size = font_size
      @text = text
      @rendering_mode = rendering_mode
      @origin = nil #: PDF::Reader::Point | nil
      @endx = nil #: Numeric | nil
      @endy = nil #: Numeric | nil
      @mergable_range = nil #: Range[Numeric] | nil
    end

    # Lazily constructed to avoid allocating a Point on every TextRun
    #: () -> PDF::Reader::Point
    def origin
      @origin ||= PDF::Reader::Point.new(@x, @y)
    end

    # Allows collections of TextRun objects to be sorted. They will be sorted
    # in order of their position on a cartesian plain - Top Left to Bottom Right
    #: (PDF::Reader::Point) -> Numeric
    def <=>(other)
      if x == other.x && y == other.y
        0
      elsif y < other.y
        1
      elsif y > other.y
        -1
      elsif x < other.x
        -1
      elsif x > other.x
        1
      else
        0 # Unreachable?
      end
    end

    #: () -> Numeric
    def x
      @x
    end

    #: () -> Numeric
    def y
      @y
    end

    #: () -> Numeric
    def endx
      @endx ||= @x + width
    end

    #: () -> Numeric
    def endy
      @endy ||= @y + font_size
    end

    #: () -> Numeric
    def mean_character_width
      @width / character_count
    end

    # false for text that paints nothing, like the invisible text layer OCR software adds to
    # scanned pages
    #
    #: () -> bool
    def visible?
      !INVISIBLE_RENDERING_MODES.include?(rendering_mode)
    end

    # runs only merge when they share a rendering mode, so a merged run's mode is true for all
    # of its text, and invisible text can still be skipped after merging
    #
    #: (PDF::Reader::TextRun) -> bool
    def mergable?(other)
      same_baseline?(other) && font_size == other.font_size &&
        rendering_mode == other.rendering_mode && mergable_range.include?(other.x)
    end

    # true when the two runs sit on the same baseline. PDFs often position glyphs with tiny
    # rounding errors, so baselines that should match can differ by a fraction of a point
    #
    #: (PDF::Reader::TextRun) -> bool
    def same_baseline?(other)
      (y - other.y).abs < [font_size, other.font_size].min * 0.01
    end

    #: (PDF::Reader::TextRun) -> PDF::Reader::TextRun
    def +(other)
      raise ArgumentError, "#{other} cannot be merged with this run" unless mergable?(other)

      # Some PDFs render explicit space characters, some don't. We'll merge runs with an extra
      # space if we suspect this file is using text positioning as pseudo spaces
      already_spaced = text.end_with?(" ") || other.text.start_with?(" ")
      # other can start up to 3pt before this run ends, so it may also end before this run does
      merged_width = [endx, other.endx].max - x
      if already_spaced || (other.x - endx) < (font_size * 0.2)
        TextRun.new(x, y, merged_width, font_size, text + other.text, rendering_mode)
      else
        TextRun.new(x, y, merged_width, font_size, "#{text} #{other.text}", rendering_mode)
      end
    end

    #: () -> String
    def inspect
      "#{text} w:#{width} f:#{font_size} @#{x},#{y}"
    end

    #: (PDF::Reader::TextRun) -> bool
    def intersect?(other_run)
      x <= other_run.endx && endx >= other_run.x &&
        endy >= other_run.y && y <= other_run.endy
    end

    # return what percentage of this text run is overlapped by another run
    #: (PDF::Reader::TextRun) -> Numeric
    def intersection_area_percent(other_run)
      return 0 unless intersect?(other_run)

      dx = [endx, other_run.endx].min - [x, other_run.x].max
      dy = [endy, other_run.endy].min - [y, other_run.y].max
      intersection_area = dx*dy

      intersection_area.to_f / area
    end

    # return what percentage of this text run is overlapped by another run horizontally
    #: (PDF::Reader::TextRun) -> Numeric
    def horizontal_overlap(other_run)
      # rectangles do not overlap (we are on the left side)
      return 0 if [x, endx].max < [other_run.x, other_run.endx].min
      # rectangles do not overlap (other_run is on the left side)
      return 0 if [other_run.x, other_run.endx].max < [x, endx].min
      a = [ [x, endx].min, [other_run.x, other_run.endx].min ].max
      b = [ [x, endx].max, [other_run.x, other_run.endx].max ].min
      return (a - b).abs
    end

    private

    #: () -> Numeric
    def area
      (endx - x) * (endy - y)
    end

    #: () -> Range[Numeric]
    def mergable_range
      @mergable_range ||= Range.new(endx - 3, endx + font_size)
    end

    # Assume string encoding is marked correctly and we can trust String#size to return a
    # character count
    #: () -> Float
    def character_count
      @text.size.to_f
    end
  end
end
