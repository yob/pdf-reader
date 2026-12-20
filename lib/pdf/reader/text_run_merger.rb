# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # Merges the single-character TextRuns drawn on a page into runs of words and
  # sentences, by joining characters that sit next to each other on the same line
  class TextRunMerger

    # a glyph smaller than this fraction of its neighbour's size never joins it
    MIN_SIZE_RATIO = 0.5
    # glyphs whose baselines differ by less than this fraction of the font size share a line
    BASELINE_TOLERANCE = 0.01
    # an off-baseline glyph must be at most this fraction of its neighbour's size to be a
    # superscript or subscript
    MAX_SCRIPT_RATIO = 0.85
    # off-baseline glyphs must overlap vertically by this fraction of the smaller font size
    MIN_OVERLAP = 0.5
    # glyphs may overlap the end of the previous glyph by this many points, for kerning
    KERNING_SLACK = 3
    # a gap wider than this fraction of the font size between glyphs is a space
    WORD_GAP = 0.2

    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def self.merge(runs)
      new(runs).merge
    end

    #: (Array[PDF::Reader::TextRun]) -> void
    def initialize(runs)
      @runs = runs #: Array[PDF::Reader::TextRun]
    end

    #: () -> Array[PDF::Reader::TextRun]
    def merge
      merged = vertical_bands.flat_map { |band| merge_band(band) }.sort
      # spaces only matter between words, so drop the ones that didn't merge into a run
      merged.reject { |run| run.text.strip.empty? }
    end

    private

    # partition runs into bands that don't overlap vertically; runs in different bands can
    # never merge or block each other
    #: () -> Array[Array[PDF::Reader::TextRun]]
    def vertical_bands
      bands = [] #: Array[Array[PDF::Reader::TextRun]]
      min_y = Float::INFINITY #: Numeric
      @runs.sort_by { |run| -run.endy }.each do |run|
        band = bands.last
        if band && run.endy >= min_y
          band << run
          min_y = run.y if run.y < min_y
        else
          bands << [run]
          min_y = run.y
        end
      end
      bands
    end

    # sweep left to right through a band, merging each glyph into the most recent compatible
    # open run and closing runs that a later glyph on their line has passed
    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def merge_band(band)
      done = [] #: Array[PDF::Reader::TextRun]
      open = [] #: Array[PDF::Reader::TextRun]
      band.sort_by { |char| [char.x, -char.y] }.each do |char|
        i = open.rindex { |run| mergable?(run, char) }
        open[i] = join(open.fetch(i), char) if i
        open << char unless i
        open.reject! { |run| closed?(run, char) && done << run }
      end
      done.concat(open)
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def closed?(run, char)
      char.x >= run.endx && overlaps_vertically?(run, char)
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def mergable?(left, right)
      same_line?(left, right) && left.rendering_mode == right.rendering_mode &&
        right.x >= left.endx - KERNING_SLACK && right.x <= left.endx + left.font_size
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def same_line?(a, b)
      min = a.font_size < b.font_size ? a.font_size : b.font_size
      max = a.font_size > b.font_size ? a.font_size : b.font_size
      return false if min < max * MIN_SIZE_RATIO

      (a.y - b.y).abs < min * BASELINE_TOLERANCE ||
        (min <= max * MAX_SCRIPT_RATIO && overlaps_vertically?(a, b))
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def overlaps_vertically?(a, b)
      overlap = [a.endy, b.endy].min - [a.y, b.y].max
      overlap >= [a.font_size, b.font_size].min * MIN_OVERLAP
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> PDF::Reader::TextRun
    def join(left, right)
      base = main_text(left, right)
      already_spaced = left.text.end_with?(" ") || right.text.start_with?(" ")
      gap = already_spaced || (right.x - left.endx) < (base.font_size * WORD_GAP) ? "" : " "
      TextRun.new(
        left.x, base.y, right.endx - left.x, base.font_size,
        "#{left.text}#{gap}#{right.text}", left.rendering_mode
      )
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> PDF::Reader::TextRun
    def main_text(left, right)
      return left if left.font_size == right.font_size

      [left, right].max_by { |run| [run.text.strip.length, run.font_size] } || left
    end
  end
end
