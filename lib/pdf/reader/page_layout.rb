# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader

  # Takes a collection of TextRun objects and renders them into a single
  # string that best approximates the way they'd appear on a render PDF page.
  #
  # media box should be a 4 number array that describes the dimensions of the
  # page to be rendered as described by the page's MediaBox attribute
  class PageLayout

    DEFAULT_FONT_SIZE = 12 #: Numeric

    # Columns of text that are pushed apart are kept at least this many spaces
    # apart, so they're still easy to tell apart
    COLUMN_GAP = 2 #: Integer

    # The runs that share a baseline, placed on the grid left to right
    class Line
      #: Numeric
      attr_reader :baseline

      #: Array[PDF::Reader::PageLayout::Placement]
      attr_reader :placements

      #: (Numeric, Array[PDF::Reader::PageLayout::Placement]) -> void
      def initialize(baseline, placements)
        @baseline = baseline #: Numeric
        @placements = placements.freeze #: Array[PDF::Reader::PageLayout::Placement]
        freeze
      end

      #: () -> Integer
      def end_col
        last = @placements.last
        last ? last.end_col : 0
      end
    end

    # A run that has been assigned a starting column on the character grid
    class Placement
      #: PDF::Reader::TextRun
      attr_reader :run

      #: Integer
      attr_reader :col

      #: (PDF::Reader::TextRun, Integer) -> void
      def initialize(run, col)
        @run = run #: PDF::Reader::TextRun
        @col = col #: Integer
        freeze
      end

      #: () -> String
      def text
        @run.text
      end

      #: () -> Integer
      def end_col
        @col + text.length
      end

      #: (PDF::Reader::PageLayout::Placement) -> bool
      def overlaps?(other)
        @col < other.end_col && other.col < end_col
      end
    end

    #: (Array[PDF::Reader::TextRun], Array[Numeric] | PDF::Reader::Rectangle) -> void
    def initialize(runs, mediabox)
      # mediabox is a 4-element array for now, but it'd be nice to switch to a
      # PDF::Reader::Rectangle at some point
      PDF::Reader::Error.validate_not_nil(mediabox, "mediabox")

      @mediabox = process_mediabox(mediabox) #: PDF::Reader::Rectangle
      @runs = runs #: Array[PDF::Reader::TextRun]
      @mean_font_size   = mean(@runs.map(&:font_size)) || DEFAULT_FONT_SIZE #: Numeric
      @mean_font_size = DEFAULT_FONT_SIZE if @mean_font_size == 0
      @median_glyph_width = median(@runs.map { |r| r.mean_character_width.abs }) || 0 #: Numeric
      @x_offset = @runs.map(&:x).sort.first || 0 #: Numeric
      lowest_y = @runs.map(&:y).sort.first || 0 #: Numeric
      @y_offset = lowest_y > 0 ? 0 : lowest_y #: Numeric
      @row_count = nil #: Numeric | nil
      @col_count = nil #: Numeric | nil
      @row_multiplier = nil #: Numeric | nil
      @col_multiplier = nil #: Numeric | nil
    end

    #: () -> String
    def to_s
      return "" if @runs.empty?
      return "" if row_count == 0

      region = TextRegion.new(@runs.select { |run| on_page?(run) }, @mean_font_size / 2)
      render(assign_rows(layout(region, 0)))
    end

    private

    # Place the lines in a region of the page. Regions either side of a gutter,
    # like the columns of a two column article, are placed independently so
    # text in one can't push text in the other around. The region right of a
    # gutter is shifted right if needed so it starts after everything on its
    # left.
    #
    # shift is the number of columns to move every run in the region right by.
    #
    #: (PDF::Reader::TextRegion, Integer) -> Array[PDF::Reader::PageLayout::Line]
    def layout(region, shift)
      if (columns = region.columns)
        left, right = columns
        left_lines = layout(left, shift)
        left_end = left_lines.map(&:end_col).max || 0
        right_start = right.runs.map(&:x).min || 0
        left_lines + layout(right, [shift, left_end + COLUMN_GAP - col_for(right_start)].max)
      elsif (rows = region.rows)
        rows.flat_map { |row| layout(row, shift) }
      else
        group_by_baseline(region.runs, &:y).map { |runs|
          Line.new(runs.fetch(0).y, place_in_columns(runs.sort_by(&:x), shift))
        }
      end
    end

    # Group items whose baselines are within baseline_tolerance of the top item
    # in the group, eg the runs in a line of text. The groups are returned top
    # to bottom, with the top item in each group first.
    #
    #: [T] (Array[T]) { (T) -> Numeric } -> Array[Array[T]]
    def group_by_baseline(items, &baseline)
      groups = [] #: Array[Array[T]]
      items.sort_by { |item| -baseline.call(item) }.each do |item|
        group = groups.last
        if group && baseline.call(group.fetch(0)) - baseline.call(item) <= baseline_tolerance
          group << item
        else
          groups << [item]
        end
      end
      groups
    end

    # Assign each line to a grid row, top to bottom. A line goes in the row
    # nearest its baseline, unless it would collide with text already in that
    # row. In that case it moves down to the first row where it fits.
    #
    # Lines from different regions that are within baseline_tolerance of each
    # other (eg the cells in a table row) are kept together: they go in the row
    # nearest the top one's baseline, and if any of them has to move down they
    # all do.
    #
    #: (Array[PDF::Reader::PageLayout::Line]) -> Array[Array[PDF::Reader::PageLayout::Placement]]
    def assign_rows(lines)
      rows = Array.new(row_count) { [] } #: Array[Array[PDF::Reader::PageLayout::Placement]]
      group_by_baseline(lines, &:baseline).each do |group|
        start = first_free_row(rows, row_for(group.fetch(0).baseline), group.flat_map(&:placements))
        group.each do |line|
          row = first_free_row(rows, start, line.placements)
          rows << [] while rows.size <= row
          rows.fetch(row).concat(line.placements)
        end
      end
      rows
    end

    # the first row from row down where placements fit without colliding
    #: (
    #|   Array[Array[PDF::Reader::PageLayout::Placement]],
    #|   Integer,
    #|   Array[PDF::Reader::PageLayout::Placement]
    #| ) -> Integer
    def first_free_row(rows, row, placements)
      row += 1 while rows[row] && collide?(rows.fetch(row), placements)
      row
    end

    # Assign each run in a line to a column. A run starts at the column nearest
    # its x position (moved right by shift), or just after the previous run if
    # that's further right, so runs in a line never overwrite each other. A run
    # that's an overprinted duplicate of one already placed (eg fake bold) is
    # dropped.
    #
    #: (Array[PDF::Reader::TextRun], Integer) -> Array[PDF::Reader::PageLayout::Placement]
    def place_in_columns(runs, shift)
      placements = [] #: Array[PDF::Reader::PageLayout::Placement]
      runs.each do |run|
        col = col_for(run.x) + shift
        previous = placements.last
        col = [col, previous.end_col + gap_between(previous.run, run)].max if previous
        placements << Placement.new(run, col)
      end
      placements
    end

    # the number of spaces to keep between two runs when the second is pushed
    # right to avoid the first. Runs that were visibly apart on the page stay
    # apart, runs that touch (eg a word split into several runs) are joined
    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> Integer
    def gap_between(left, right)
      right.x - left.endx > @median_glyph_width / 2 ? 1 : 0
    end

    #: (
    #|   Array[PDF::Reader::PageLayout::Placement],
    #|   Array[PDF::Reader::PageLayout::Placement]
    #| ) -> bool
    def collide?(placed, placements)
      placements.any? { |a| placed.any? { |b| a.overlaps?(b) } }
    end

    #: (Array[Array[PDF::Reader::PageLayout::Placement]]) -> String
    def render(rows)
      page = rows.map { |placements|
        # runs pushed right to avoid a collision can end past col_count
        row = " " * [col_count, placements.map(&:end_col).max || 0].max
        placements.each { |p| local_string_insert(row, p.text, p.col) }
        row
      }
      interesting_rows(page).map(&:rstrip).join("\n")
    end

    #: (PDF::Reader::TextRun) -> bool
    def on_page?(run)
      x_pos = col_for(run.x)
      y_pos = (row_count - ((run.y - @y_offset) / row_multiplier).round).to_i
      (0..row_count).cover?(y_pos) && (0..col_count).cover?(x_pos)
    end

    #: (Numeric) -> Integer
    def col_for(x)
      ((x - @x_offset) / col_multiplier).round.to_i
    end

    #: (Numeric) -> Integer
    def row_for(y)
      row = row_count - ((y - @y_offset) / row_multiplier).round - 1
      [row.to_i, 0].max
    end

    # two runs sit on the same line of text when their baselines are closer
    # than this. It's well under a grid row, so two distinct lines that round
    # to the same row are kept apart
    #: () -> Numeric
    def baseline_tolerance
      row_multiplier * 0.25
    end

    #: () -> Numeric
    def page_width
      @mediabox.width
    end

    #: () -> Numeric
    def page_height
      @mediabox.height
    end

    # given an array of strings, return a new array with empty rows from the
    # beginning and end removed.
    #
    #   interesting_rows([ "", "one", "two", "" ])
    #   => [ "one", "two" ]
    #
    #: (untyped) -> untyped
    def interesting_rows(rows)
      line_lengths = rows.map { |l| l.strip.length }

      return [] if line_lengths.all?(&:zero?)

      first_line_with_text = line_lengths.index { |l| l > 0 }
      last_line_with_text  = line_lengths.size - line_lengths.reverse.index { |l| l > 0 }
      interesting_line_count = last_line_with_text - first_line_with_text
      rows[first_line_with_text, interesting_line_count].map
    end

    #: () -> untyped
    def row_count
      @row_count ||= (page_height / @mean_font_size).floor
    end

    #: () -> untyped
    def col_count
      @col_count ||= ((page_width  / @median_glyph_width) * 1.05).floor
    end

    #: () -> untyped
    def row_multiplier
      @row_multiplier ||= page_height.to_f / row_count.to_f
    end

    #: () -> untyped
    def col_multiplier
      @col_multiplier ||= page_width.to_f / col_count.to_f
    end

    #: (untyped) -> untyped
    def mean(collection)
      if collection.size == 0
        0
      else
        collection.inject(0) { |accum, v| accum + v} / collection.size.to_f
      end
    end

    #: (untyped) -> untyped
    def median(collection)
      if collection.size == 0
        0
      else
        collection.sort[(collection.size * 0.5).floor]
      end
    end

    #: (untyped, untyped, untyped) -> untyped
    def local_string_insert(haystack, needle, index)
      haystack[index, needle.length] = needle
    end

    #: (untyped) -> untyped
    def process_mediabox(mediabox)
      if mediabox.is_a?(Array)
        msg = "Passing the mediabox to PageLayout as an Array is deprecated," +
          " please use a Rectangle instead"
        $stderr.puts msg
        PDF::Reader::Rectangle.from_array(mediabox)
      else
        mediabox
      end
    end

  end
end
