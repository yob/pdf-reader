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

    # Text smaller than the main text of its line is a superscript when it's raised by at least
    # this fraction of the main font size, or a subscript when it's lowered by at least
    # SUBSCRIPT_DROP. Text that's only slightly off the baseline, like a glyph from another
    # font, is neither
    SUPERSCRIPT_RISE = 0.25 #: Numeric
    SUBSCRIPT_DROP = 0.12 #: Numeric

    # Unicode superscript forms. Unicode has no superscript q
    SUPERSCRIPTS = {
      "0" => "⁰", "1" => "¹", "2" => "²", "3" => "³", "4" => "⁴", "5" => "⁵", "6" => "⁶",
      "7" => "⁷", "8" => "⁸", "9" => "⁹", "+" => "⁺", "-" => "⁻", "−" => "⁻", "=" => "⁼",
      "(" => "⁽", ")" => "⁾", "a" => "ᵃ", "b" => "ᵇ", "c" => "ᶜ", "d" => "ᵈ", "e" => "ᵉ",
      "f" => "ᶠ", "g" => "ᵍ", "h" => "ʰ", "i" => "ⁱ", "j" => "ʲ", "k" => "ᵏ", "l" => "ˡ",
      "m" => "ᵐ", "n" => "ⁿ", "o" => "ᵒ", "p" => "ᵖ", "r" => "ʳ", "s" => "ˢ", "t" => "ᵗ",
      "u" => "ᵘ", "v" => "ᵛ", "w" => "ʷ", "x" => "ˣ", "y" => "ʸ", "z" => "ᶻ",
    }.freeze #: Hash[String, String]

    # Unicode subscript forms, which only exist for some letters
    SUBSCRIPTS = {
      "0" => "₀", "1" => "₁", "2" => "₂", "3" => "₃", "4" => "₄", "5" => "₅", "6" => "₆",
      "7" => "₇", "8" => "₈", "9" => "₉", "+" => "₊", "-" => "₋", "−" => "₋", "=" => "₌",
      "(" => "₍", ")" => "₎", "a" => "ₐ", "e" => "ₑ", "h" => "ₕ", "i" => "ᵢ", "j" => "ⱼ",
      "k" => "ₖ", "l" => "ₗ", "m" => "ₘ", "n" => "ₙ", "o" => "ₒ", "p" => "ₚ", "r" => "ᵣ",
      "s" => "ₛ", "t" => "ₜ", "u" => "ᵤ", "v" => "ᵥ", "x" => "ₓ",
    }.freeze #: Hash[String, String]

    # Runs closer than this fraction of the median glyph width touch on the page, like a letter
    # and an accent drawn in another font, so they're placed side by side to read as one word
    TOUCHING_GAP = 0.2 #: Numeric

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

    # unicode_scripts: false keeps superscripts and subscripts as the characters they're drawn
    # with, instead of their Unicode forms
    #
    #: (
    #|   Array[PDF::Reader::TextRun],
    #|   Array[Numeric] | PDF::Reader::Rectangle,
    #|   ?unicode_scripts: bool
    #| ) -> void
    def initialize(runs, mediabox, unicode_scripts: true)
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
      @unicode_scripts = unicode_scripts #: bool
    end

    #: () -> String
    def to_s
      return "" if @runs.empty?
      # the page is too small to fit a single row of text
      return "" if @mediabox.height < @mean_font_size

      render(assign_rows(layout(TextRegion.new(@runs, @mean_font_size / 2), 0)))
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
        lines(region.runs, shift)
      end
    end

    # Group runs into lines, and place each line's runs on the grid
    #
    #: (Array[PDF::Reader::TextRun], Integer) -> Array[PDF::Reader::PageLayout::Line]
    def lines(runs, shift)
      baselines = line_baselines(runs)
      group_by_baseline(runs) { |run| baselines.fetch(run) }.map { |line|
        baseline = baselines.fetch(line.fetch(0))
        line = unicode_scripts(line) if @unicode_scripts
        Line.new(baseline, place_in_columns(line.sort_by(&:x), shift))
      }
    end

    # The runs in a line, with each superscript and subscript in its Unicode forms when Unicode
    # has a form for every character in it
    #
    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def unicode_scripts(line)
      main = line.max_by { |run| [run.font_size, run.text.length] } || line.fetch(0)
      line.map { |run| unicode_script(run, main) }
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> PDF::Reader::TextRun
    def unicode_script(run, main)
      forms = script_forms(run, main)
      chars = run.text.chars
      return run unless forms && chars.all? { |c| forms.key?(c) }

      text = chars.map { |c| forms.fetch(c) }.join
      TextRun.new(run.x, run.y, run.width, run.font_size, text, run.rendering_mode)
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> Hash[String, String]?
    def script_forms(run, main)
      return unless run.font_size < main.font_size

      offset = (run.y - main.y) / main.font_size.to_f
      if offset >= SUPERSCRIPT_RISE
        SUPERSCRIPTS
      elsif offset <= -SUBSCRIPT_DROP
        SUBSCRIPTS
      end
    end

    # The baseline of the line each run belongs to: its own, or for a superscript or subscript,
    # the baseline of the text it touches
    #
    #: (Array[PDF::Reader::TextRun]) -> Hash[PDF::Reader::TextRun, Numeric]
    def line_baselines(runs)
      baselines = {}.compare_by_identity #: Hash[PDF::Reader::TextRun, Numeric]
      runs.each do |run|
        host = runs.find { |other| script_of?(run, other) }
        baselines[run] = host ? host.y : run.y
      end
      baselines
    end

    # a script is smaller than the text it belongs to, on a different baseline but overlapping it
    # vertically, and touches its start or end
    #
    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def script_of?(script, text)
      script.font_size < text.font_size &&
        (script.y - text.y).abs > baseline_tolerance &&
        script.y < text.endy && text.y < script.endy &&
        ((script.x - text.endx).abs < @median_glyph_width * TOUCHING_GAP ||
          (text.x - script.endx).abs < @median_glyph_width * TOUCHING_GAP)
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
      rows = [] #: Array[Array[PDF::Reader::PageLayout::Placement]]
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
    # that touches the previous one starts right after it, so the grid can't
    # split a word in two.
    #
    #: (Array[PDF::Reader::TextRun], Integer) -> Array[PDF::Reader::PageLayout::Placement]
    def place_in_columns(runs, shift)
      placements = [] #: Array[PDF::Reader::PageLayout::Placement]
      runs.each do |run|
        col = col_for(run.x) + shift
        previous = placements.last
        if previous && touching?(previous.run, run)
          col = previous.end_col
        elsif previous
          col = [col, previous.end_col + gap_between(previous.run, run)].max
        end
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

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def touching?(left, right)
      right.x - left.endx < @median_glyph_width * TOUCHING_GAP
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
