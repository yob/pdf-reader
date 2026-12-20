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

    # The grid has at most this many rows down the page and columns across it. Tiny text can
    # make the grid's cells tiny too, and without a cap a page of a few KB can need gigabytes
    # of spaces to render. Text that's smaller than the cap allows is squeezed together, but
    # runs are never placed on top of each other so none of it is lost
    MAX_GRID_SIZE = 2000 #: Integer

    # The runs that share a baseline, placed left to right, and the row they're in counted
    # from the top of their block
    class Line
      #: Integer
      attr_reader :row

      #: Array[PDF::Reader::PageLayout::Placement]
      attr_reader :placements

      #: (Integer, Array[PDF::Reader::PageLayout::Placement]) -> void
      def initialize(row, placements)
        @row = row #: Integer
        @placements = placements.freeze #: Array[PDF::Reader::PageLayout::Placement]
        freeze
      end

      #: () -> Integer
      def end_col
        last = @placements.last
        last ? last.end_col : 0
      end
    end

    # The lines of a region with no blank space across it, like a paragraph or a table cell.
    # A block is placed on the grid as a unit, by its top left corner, so blocks with the same
    # top or left edge on the page line up in the text too
    class Block
      # the top and bottom of the block's text on the page, in points
      #: Numeric
      attr_reader :top

      #: Numeric
      attr_reader :bottom

      #: Array[PDF::Reader::PageLayout::Line]
      attr_reader :lines

      # the top and bottom allow for ascenders and descenders, like TextRegion
      #: (Array[PDF::Reader::TextRun], Array[PDF::Reader::PageLayout::Line]) -> void
      def initialize(runs, lines)
        @top = runs.map { |run| run.y + run.font_size * 0.8 }.max || 0 #: Numeric
        @bottom = runs.map { |run| run.y - run.font_size * 0.2 }.min || 0 #: Numeric
        @lines = lines.freeze #: Array[PDF::Reader::PageLayout::Line]
        freeze
      end

      # each line's row in the block and its placements, moved right by shift columns
      #: (Integer) -> Array[[Integer, Array[PDF::Reader::PageLayout::Placement]]]
      def shifted_lines(shift)
        @lines.map { |line|
          [line.row, line.placements.map { |p| Placement.new(p.run, p.col + shift) }]
        }
      end

      #: () -> Integer
      def left_col
        @lines.map { |line| line.placements.fetch(0).col }.min || 0
      end

      #: () -> Integer
      def end_col
        @lines.map(&:end_col).max || 0
      end

      # true when the two blocks share some of the same height on the page
      #: (PDF::Reader::PageLayout::Block) -> bool
      def beside?(other)
        @bottom < other.top && other.bottom < @top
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
      @mean_font_size   = mean(@runs.map(&:font_size)) #: Numeric
      @mean_font_size = DEFAULT_FONT_SIZE if @mean_font_size == 0
      @median_glyph_width = median(@runs.map { |r| r.mean_character_width.abs }) #: Numeric
      @x_offset = @runs.map(&:x).min || 0 #: Numeric
      lowest_y = @runs.map(&:y).min || 0 #: Numeric
      @y_offset = lowest_y > 0 ? 0 : lowest_y #: Numeric
      @top = @runs.map(&:y).max || 0 #: Numeric
      @row_height = nil #: Numeric | nil
      @col_width = nil #: Numeric | nil
    end

    #: () -> String
    def to_s
      return "" if @runs.empty?
      # the page is too small to fit a single row of text
      return "" if @mediabox.height < @mean_font_size

      render(place_blocks(blocks(TextRegion.new(@runs, @mean_font_size / 2))))
    end

    private

    # Split a region of the page along its gaps until each part has no blank space across it,
    # and make a block from each part
    #
    #: (PDF::Reader::TextRegion) -> Array[PDF::Reader::PageLayout::Block]
    def blocks(region)
      if (parts = region.columns || region.rows)
        parts.flat_map { |part| blocks(part) }
      else
        [block_for(region.runs)]
      end
    end

    # A block's lines have no blank space between them, so each line goes at most one row below
    # the line above it, even when its baseline would round to a row further down. A line that
    # rounds to the same row as the line above shares it, unless their text would overlap.
    #
    #: (Array[PDF::Reader::TextRun]) -> PDF::Reader::PageLayout::Block
    def block_for(runs)
      row = 0
      above = nil #: Numeric?
      in_row = [] #: Array[PDF::Reader::PageLayout::Placement]
      lines = group_by_baseline(runs, &:y).map { |line_runs|
        y = line_runs.fetch(0).y
        placements = place_in_columns(line_runs.sort_by(&:x))
        if above && (row_for(y) > row_for(above) || collide?(in_row, placements))
          row += 1
          in_row = []
        end
        above = y
        in_row += placements
        Line.new(row, placements)
      }
      Block.new(runs, lines)
    end

    # Place each block on the grid with its top left corner in the cell nearest the top left of
    # its text on the page. Blocks whose text would run into a block to their right push that
    # block right, and every block with the same left edge moves with it, so columns stay
    # straight. A block that would overlap text already placed moves down, as a unit, until it
    # fits.
    #
    #: (Array[PDF::Reader::PageLayout::Block]) -> Array[Array[PDF::Reader::PageLayout::Placement]]
    def place_blocks(blocks)
      shifts = column_shifts(blocks)
      page_top = blocks.map(&:top).max || 0
      rows = [] #: Array[Array[PDF::Reader::PageLayout::Placement]]
      blocks.sort_by { |block| [-block.top, block.left_col] }.each do |block|
        lines = block.shifted_lines(shifts.fetch(block.left_col))
        row = ((page_top - block.top) / row_height).round.to_i
        add_lines(rows, free_row(rows, row, lines), lines)
      end
      rows
    end

    #: (
    #|   Array[Array[PDF::Reader::PageLayout::Placement]],
    #|   Integer,
    #|   Array[[Integer, Array[PDF::Reader::PageLayout::Placement]]]
    #| ) -> void
    def add_lines(rows, row, lines)
      lines.each do |offset, placed|
        rows << [] while rows.size <= row + offset
        rows.fetch(row + offset).concat(placed)
      end
    end

    # the first row from row down where a block's lines fit without overlapping placed text
    #: (
    #|   Array[Array[PDF::Reader::PageLayout::Placement]],
    #|   Integer,
    #|   Array[[Integer, Array[PDF::Reader::PageLayout::Placement]]]
    #| ) -> Integer
    def free_row(rows, row, lines)
      row += 1 while lines.any? { |offset, placed| collide?(rows[row + offset] || [], placed) }
      row
    end

    # How many columns to move the blocks that start in each column right by, so they start
    # after the text in any block beside them on their left. Blocks that start in the same
    # column all move by the same amount.
    #
    #: (Array[PDF::Reader::PageLayout::Block]) -> Hash[Integer, Integer]
    def column_shifts(blocks)
      shifts = {} #: Hash[Integer, Integer]
      blocks.group_by(&:left_col).sort.each do |col, starting_here|
        ends = starting_here.flat_map { |block|
          blocks.select { |left| left.left_col < col && left.beside?(block) }.map { |left|
            left.end_col + shifts.fetch(left.left_col) + COLUMN_GAP - col
          }
        }
        shifts[col] = [ends.max || 0, 0].max
      end
      shifts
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

    # Assign each run in a line to a column. A run starts at the column nearest
    # its x position, or just after the previous run if that's further right, so
    # runs in a line never overwrite each other.
    #
    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::PageLayout::Placement]
    def place_in_columns(runs)
      placements = [] #: Array[PDF::Reader::PageLayout::Placement]
      runs.each do |run|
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

    #: (
    #|   Array[PDF::Reader::PageLayout::Placement],
    #|   Array[PDF::Reader::PageLayout::Placement]
    #| ) -> bool
    def collide?(placed, placements)
      placements.any? { |a| placed.any? { |b| a.overlaps?(b) } }
    end

    # Build a string for each row, and join them with blank rows trimmed from
    # the start and end
    #
    #: (Array[Array[PDF::Reader::PageLayout::Placement]]) -> String
    def render(rows)
      page = rows.map { |placements|
        row = " " * (placements.map(&:end_col).max || 0)
        placements.each { |p| local_string_insert(row, p.text, p.col) }
        row.rstrip
      }
      page.drop_while(&:empty?).reverse.drop_while(&:empty?).reverse.join("\n")
    end

    #: (Numeric) -> Integer
    def col_for(x)
      ((x - @x_offset) / col_width).round.to_i
    end

    # rows are counted down from the top line of text
    #: (Numeric) -> Integer
    def row_for(y)
      (((@top - @y_offset) / row_height).round - ((y - @y_offset) / row_height).round).to_i
    end

    # two runs sit on the same line of text when their baselines are closer
    # than this. It's well under a grid row, so two distinct lines that round
    # to the same row are kept apart
    #: () -> Numeric
    def baseline_tolerance
      row_height * 0.25
    end

    # The height of a grid row in points: about the mean font size, adjusted
    # so a whole number of rows fit on the page, and no more than MAX_GRID_SIZE
    #: () -> Numeric
    def row_height
      @row_height ||= begin
        rows = [@mediabox.height / @mean_font_size, MAX_GRID_SIZE].min
        @mediabox.height / rows.floor.to_f
      end
    end

    # The width of a grid column in points: a little under the median glyph
    # width, adjusted so a whole number of columns fit across the page, and no
    # more than MAX_GRID_SIZE
    #: () -> Numeric
    def col_width
      @col_width ||= begin
        cols = [(@mediabox.width / @median_glyph_width) * 1.05, MAX_GRID_SIZE].min
        @mediabox.width / cols.floor.to_f
      end
    end

    #: (Array[untyped]) -> Numeric
    def mean(collection)
      if collection.size == 0
        0
      else
        collection.inject(0) { |accum, v| accum + v} / collection.size.to_f
      end
    end

    #: (Array[untyped]) -> Numeric
    def median(collection)
      if collection.size == 0
        0
      else
        collection.sort[(collection.size * 0.5).floor]
      end
    end

    #: (untyped, untyped, untyped) -> void
    def local_string_insert(haystack, needle, index)
      haystack[index, needle.length] = needle
    end

    #: (Array[Numeric] | PDF::Reader::Rectangle) -> PDF::Reader::Rectangle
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
