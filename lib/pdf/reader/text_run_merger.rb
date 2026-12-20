# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # Merges the single-character TextRuns drawn on a page into runs of words and
  # sentences, by joining characters that sit next to each other on the same line
  class TextRunMerger

    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def self.merge(runs)
      lines = group_into_lines(runs)
      line_of = line_numbers(lines)
      by_x = runs.sort_by(&:x)
      merged = lines.flat_map { |chars|
        group_chars_into_runs(chars.sort_by { |char| [char.x, -char.y] }, by_x, line_of)
      }.sort
      # spaces only matter between words, so drop the ones that didn't merge into a run
      merged.reject { |run| run.text.strip.empty? }
    end

    # group characters into lines of text, top to bottom. Each character is compared with the
    # largest one in the line so far, so a superscript at the top of a line doesn't keep a
    # subscript out of it
    #
    #: (Array[PDF::Reader::TextRun]) -> Array[Array[PDF::Reader::TextRun]]
    def self.group_into_lines(runs)
      lines = [] #: Array[Array[PDF::Reader::TextRun]]
      largest = nil #: PDF::Reader::TextRun | nil
      runs.sort.each do |char|
        line = lines.last
        if line && largest && largest.same_line?(char)
          line << char
          largest = char if char.font_size > largest.font_size
        else
          lines << [char]
          largest = char
        end
      end
      lines
    end

    # the index of the line each character is in
    #
    #: (Array[Array[PDF::Reader::TextRun]]) -> Hash[PDF::Reader::TextRun, Integer]
    def self.line_numbers(lines)
      line_of = {}.compare_by_identity #: Hash[PDF::Reader::TextRun, Integer]
      lines.each_with_index { |line, i| line.each { |char| line_of[char] = i } }
      line_of
    end

    #: (
    #|   Array[PDF::Reader::TextRun],
    #|   Array[PDF::Reader::TextRun],
    #|   Hash[PDF::Reader::TextRun, Integer]
    #| ) -> Array[PDF::Reader::TextRun]
    def self.group_chars_into_runs(chars, by_x, line_of)
      runs = [] #: Array[PDF::Reader::TextRun]
      # a line can hold text on more than one baseline, like two lines of small text beside
      # one line of large text, so each character joins the latest run it can merge with
      open = [] #: Array[Integer]
      chars.each do |char|
        # runs that end too far left of this character can't merge with anything after it
        open.select! { |j| runs.fetch(j).endx + runs.fetch(j).font_size >= char.x }
        k = open.rindex { |j|
          run = runs.fetch(j)
          run.mergable?(char) && !gap_occupied?(run, char, by_x, line_of)
        }
        if k
          i = open.fetch(k)
          runs[i] = runs.fetch(i) + char
        else
          open << runs.size
          runs << char
        end
      end
      runs
    end

    # true when a glyph from another line is drawn in the gap between two runs, like an
    # operator drawn on a different baseline. Merging the runs would leave it nowhere to go
    #
    #: (
    #|   PDF::Reader::TextRun,
    #|   PDF::Reader::TextRun,
    #|   Array[PDF::Reader::TextRun],
    #|   Hash[PDF::Reader::TextRun, Integer]
    #| ) -> bool
    def self.gap_occupied?(left, right, by_x, line_of)
      # most glyphs touch the one before them, with no room for anything in between
      return false if right.x - left.endx < left.font_size * 0.1

      # Array#bsearch_index needs ruby 2.3
      i = (0...by_x.size).bsearch { |j| by_x.fetch(j).x >= left.endx } || by_x.size
      while (char = by_x[i]) && char.x < right.x
        return true if line_of[char] != line_of[right] && char.overlaps_vertically?(left)
        i += 1
      end
      false
    end
  end
end
