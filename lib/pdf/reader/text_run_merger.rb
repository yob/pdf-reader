# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # Merges the single-character TextRuns drawn on a page into runs of words and
  # sentences, by joining characters that sit next to each other on the same line
  class TextRunMerger

    # A glyph that starts this fraction of the font size or less before the end of a run has
    # passed it, even when the two touch
    PASSED_TOLERANCE = 0.2 #: Numeric

    # A glyph must overlap a run vertically by this fraction of the smaller font size to close
    # it, so the lines of a tightly set paragraph don't close each other
    MIN_OVERLAP = 0.5 #: Numeric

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

    # sweep left to right through a band, merging each glyph into the most recent open run it
    # can join, and closing runs that a later glyph overlapping them has passed
    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def merge_band(band)
      done = [] #: Array[PDF::Reader::TextRun]
      open = [] #: Array[PDF::Reader::TextRun]
      band.sort_by { |char| [char.x, -char.y] }.each do |char|
        i = open.rindex { |run| run.mergable?(char) }
        if i
          joined = open[i] = open.fetch(i) + char
        else
          open << (joined = char)
        end
        open.reject! { |run| !run.equal?(joined) && closed?(run, char) && done << run }
      end
      done.concat(open)
    end

    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def closed?(run, char)
      overlap = [run.endy, char.endy].min - [run.y, char.y].max
      char.x >= run.endx - run.font_size * PASSED_TOLERANCE &&
        overlap >= [run.font_size, char.font_size].min * MIN_OVERLAP
    end
  end
end
