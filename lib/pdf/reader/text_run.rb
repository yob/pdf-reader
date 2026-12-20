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
      same_line?(other) && rendering_mode == other.rendering_mode &&
        mergable_range.include?(other.x)
    end

    # true when the two runs belong on the same line of text: the same size and baseline, or
    # one is a smaller superscript or subscript drawn within the height of the other
    #
    #: (PDF::Reader::TextRun) -> bool
    def same_line?(other)
      if font_size == other.font_size
        (y - other.y).abs < font_size * 0.01
      else
        sizes = [font_size, other.font_size]
        sizes.min.to_f >= sizes.max.to_f * 0.5 && overlaps_vertically?(other)
      end
    end

    # true when the two runs share at least half the height of the smaller one
    #
    #: (PDF::Reader::TextRun) -> bool
    def overlaps_vertically?(other)
      overlap = [endy, other.endy].min - [y, other.y].max
      overlap >= [font_size, other.font_size].min * 0.5
    end

    #: (PDF::Reader::TextRun) -> PDF::Reader::TextRun
    def +(other)
      raise ArgumentError, "#{other} cannot be merged with this run" unless mergable?(other)

      # the merged run takes the baseline and size of the main text, not a superscript, a
      # subscript, or a space drawn in another font
      base = self
      if font_size != other.font_size
        base = [self, other].max_by { |run| [run.text.strip.length, run.font_size] } || self
      end
      # Some PDFs render explicit space characters, some don't. We'll merge runs with an extra
      # space if we suspect this file is using text positioning as pseudo spaces
      already_spaced = text.end_with?(" ") || other.text.start_with?(" ")
      merged_text = if already_spaced || (other.x - endx) < (base.font_size * 0.2)
        text + other.text
      else
        "#{text} #{other.text}"
      end
      TextRun.new(x, base.y, other.endx - x, base.font_size, merged_text, rendering_mode)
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
