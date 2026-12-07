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

    # A group of runs that share a baseline, sorted left to right
    class Line
      #: Numeric
      attr_reader :baseline

      #: Array[PDF::Reader::TextRun]
      attr_reader :runs

      #: (Numeric, Array[PDF::Reader::TextRun]) -> void
      def initialize(baseline, runs)
        @baseline = baseline #: Numeric
        @runs = runs.freeze #: Array[PDF::Reader::TextRun]
        freeze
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

      lines = group_into_lines(@runs.select { |run| on_page?(run) })
      render(assign_rows(lines))
    end

    private

    # Group runs into lines of text. Runs whose baselines are within
    # baseline_tolerance of the top run in a line join that line. The lines are
    # returned top to bottom.
    #
    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::PageLayout::Line]
    def group_into_lines(runs)
      groups = [] #: Array[Array[PDF::Reader::TextRun]]
      runs.sort_by { |run| -run.y }.each do |run|
        group = groups.last
        if group && group.fetch(0).y - run.y <= baseline_tolerance
          group << run
        else
          groups << [run]
        end
      end
      groups.map { |group| Line.new(group.fetch(0).y, group.sort_by(&:x)) }
    end

    # Assign each line to a grid row. A line goes in the row nearest its
    # baseline, unless it would collide with text already in that row. In that
    # case it moves down to the first row where it fits.
    #
    #: (Array[PDF::Reader::PageLayout::Line]) -> Array[Array[PDF::Reader::PageLayout::Placement]]
    def assign_rows(lines)
      rows = Array.new(row_count) { [] } #: Array[Array[PDF::Reader::PageLayout::Placement]]
      lines.each do |line|
        placements = place_in_columns(line)
        row = row_for(line.baseline)
        row += 1 while rows[row] && collide?(rows.fetch(row), placements)
        rows << [] while rows.size <= row
        rows.fetch(row).concat(placements)
      end
      rows
    end

    # Assign each run in a line to a column. A run starts at the column nearest
    # its x position, or just after the previous run if that's further right, so
    # runs in a line never overwrite each other. A run that's an overprinted
    # duplicate of one already placed (eg fake bold) is dropped.
    #
    #: (PDF::Reader::PageLayout::Line) -> Array[PDF::Reader::PageLayout::Placement]
    def place_in_columns(line)
      placements = [] #: Array[PDF::Reader::PageLayout::Placement]
      line.runs.each do |run|
        col = col_for(run.x)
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

    #: (Array[PDF::Reader::PageLayout::Placement], Array[PDF::Reader::PageLayout::Placement]) -> bool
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
