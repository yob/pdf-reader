# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'pdf/reader/overlapping_runs_filter'
require 'pdf/reader/zero_width_runs_filter'

class PDF::Reader

  # Takes a collection of TextRun objects and renders them into a single
  # string that best approximates the way they'd appear on a render PDF page.
  #
  # media box should be a 4 number array that describes the dimensions of the
  # page to be rendered as described by the page's MediaBox attribute
  class PageLayout

    DEFAULT_FONT_SIZE = 12 #: Numeric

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

      page = row_count.times.map { |i| [[(" " * col_count), []]] }
      @runs.each do |run|
        x_pos = ((run.x - @x_offset) / col_multiplier).round
        y_pos = row_count - ((run.y - @y_offset) / row_multiplier).round
        if y_pos <= row_count && y_pos >= 0 && x_pos <= col_count && x_pos >= 0
          place_run(page[y_pos-1], run, x_pos)
        end
      end
      interesting_rows(page.flatten(1).map(&:first)).map(&:rstrip).join("\n")
    end

    private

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

    # Write a run into one of the lines of a grid row without overwriting
    # text that's already there.
    #
    # Each line is a [String, spans] pair, where spans are [x_start, x_end,
    # baseline_y, text] tuples for the runs already written to that line.
    #
    # - a run identical to one already occupying the same cells is a no-op
    #   (overprinted duplicates, eg fake bold)
    # - a run sharing the baseline of the run it would overwrite is shifted
    #   right to the first free column, so adjacent runs on one line keep all
    #   their characters
    # - a run with a different baseline colliding in every existing line gets
    #   a new line appended to the row, so lines whose baselines round to the
    #   same grid row are no longer lost
    #
    #: (untyped, PDF::Reader::TextRun, Numeric) -> void
    def place_run(lines, run, x_pos)
      len = run.text.length
      lines.each do |line, spans|
        overlaps = spans.select { |s| s[0] < x_pos + len && x_pos < s[1] }
        return if duplicate?(overlaps, run, x_pos)
        next unless same_line?(overlaps, run)
        x = free_x(spans, x_pos, len)
        next if x > line.length
        local_string_insert(line, run.text, x)
        return spans << [x, x + len, run.y, run.text]
      end
      line = " " * col_count
      local_string_insert(line, run.text, x_pos)
      lines << [line, [[x_pos, x_pos + len, run.y, run.text]]]
    end

    # the needle's cells already hold the same text: an overprinted duplicate
    # (eg fake bold), nothing to do
    #: (untyped, PDF::Reader::TextRun, Numeric) -> bool
    def duplicate?(overlaps, run, x_pos)
      overlaps.any? { |s| s[3] == run.text && s[0] <= x_pos && s[1] >= x_pos + run.text.length }
    end

    # every run under the needle shares its baseline, so the collision is
    # adjacent text on one line and the run may be shifted within the line
    #: (untyped, PDF::Reader::TextRun) -> bool
    def same_line?(overlaps, run)
      overlaps.all? { |s| (s[2] - run.y).abs <= baseline_tolerance }
    end

    # first column >= x where a needle of `len` chars collides with no span
    #: (untyped, Numeric, Numeric) -> Numeric
    def free_x(spans, x, len)
      x += 1 while spans.any? { |s| s[0] < x + len && x < s[1] }
      x
    end

    # two runs sit on the same text line when their baselines are closer than
    # this; well under a grid row pitch so a distinct second line that rounds
    # into the same row is still treated as its own line
    #: () -> Numeric
    def baseline_tolerance
      row_multiplier * 0.25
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
