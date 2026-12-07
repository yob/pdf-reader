# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # An area of a page and the TextRuns in it, which can be split into smaller
  # regions along the gaps between blocks of text (a recursive XY-cut).
  #
  # A page with a title above two columns of text first splits into rows (the
  # title, then the columns), and then the lower row splits into the two columns.
  class TextRegion

    # A gutter must have text beside it on at least this many lines on each
    # side, so a single wide gap between words isn't mistaken for one
    MIN_GUTTER_LINES = 3 #: Integer

    #: Array[PDF::Reader::TextRun]
    attr_reader :runs

    # min_gap is the narrowest gap, in either direction, that the region can be
    # split along
    #
    #: (Array[PDF::Reader::TextRun], Numeric) -> void
    def initialize(runs, min_gap)
      @runs = runs #: Array[PDF::Reader::TextRun]
      @min_gap = min_gap #: Numeric
    end

    # The regions either side of the widest vertical gap that no run crosses (a
    # gutter), left then right. nil if there's no gutter.
    #
    #: () -> [PDF::Reader::TextRegion, PDF::Reader::TextRegion]?
    def columns
      gutter = find_gutter
      return nil unless gutter

      left, right = @runs.partition { |run| run.x < gutter }
      [TextRegion.new(left, @min_gap), TextRegion.new(right, @min_gap)]
    end

    # The regions either side of the widest horizontal gap that no run crosses,
    # top then bottom. nil if there's no gap.
    #
    #: () -> [PDF::Reader::TextRegion, PDF::Reader::TextRegion]?
    def rows
      band = find_band
      return nil unless band

      above, below = @runs.partition { |run| bottom(run) >= band }
      [TextRegion.new(above, @min_gap), TextRegion.new(below, @min_gap)]
    end

    private

    # The x position where the widest gutter ends, if there is one
    #
    #: () -> Numeric?
    def find_gutter
      best_width = 0 #: Numeric
      best = nil #: Numeric?
      right_edge = nil #: Numeric?
      @runs.sort_by(&:x).each do |run|
        width = right_edge ? run.x - right_edge : 0
        if right_edge && width >= @min_gap && width > best_width && gutter_lines?(right_edge, run.x)
          best_width = width
          best = run.x
        end
        right_edge = [right_edge || run.endx, run.endx].max
      end
      best
    end

    #: (Numeric, Numeric) -> bool
    def gutter_lines?(left, right)
      left_lines = @runs.select { |run| run.endx <= left }.map { |run| run.y.round }.uniq
      right_lines = @runs.select { |run| run.x >= right }.map { |run| run.y.round }.uniq
      left_lines.size >= MIN_GUTTER_LINES && right_lines.size >= MIN_GUTTER_LINES
    end

    # The y position of the bottom of the widest horizontal gap, if there is one
    #
    #: () -> Numeric?
    def find_band
      best_height = 0 #: Numeric
      best = nil #: Numeric?
      bottom_edge = nil #: Numeric?
      @runs.sort_by { |run| -top(run) }.each do |run|
        height = bottom_edge ? bottom_edge - top(run) : 0
        if bottom_edge && height >= @min_gap && height > best_height
          best_height = height
          best = bottom_edge
        end
        bottom_edge = [bottom_edge || bottom(run), bottom(run)].min
      end
      best
    end

    # approximate vertical extent of a run, allowing for ascenders and descenders
    #: (PDF::Reader::TextRun) -> Numeric
    def top(run)
      run.y + run.font_size * 0.8
    end

    #: (PDF::Reader::TextRun) -> Numeric
    def bottom(run)
      run.y - run.font_size * 0.2
    end
  end
end
