# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # Merges the single-character TextRuns drawn on a page into runs of words and
  # sentences, by joining characters that sit next to each other on the same line
  class TextRunMerger

    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def self.merge(runs)
      lines = [] #: Array[Array[PDF::Reader::TextRun]]
      runs.sort.each do |char|
        line = lines.last
        if line && line.fetch(0).same_baseline?(char)
          line << char
        else
          lines << [char]
        end
      end
      merged = lines.flat_map { |chars|
        group_chars_into_runs(chars.sort_by { |char| [char.x, -char.y] })
      }.sort
      # spaces only matter between words, so drop the ones that didn't merge into a run
      merged.reject { |run| run.text.strip.empty? }
    end

    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def self.group_chars_into_runs(chars)
      runs = [] #: Array[PDF::Reader::TextRun]
      chars.each do |char|
        last = runs.last
        if last && last.mergable?(char)
          runs[-1] = last + char
        else
          runs << char
        end
      end
      runs
    end
  end
end
