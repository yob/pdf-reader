# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # There's no point rendering zero-width characters, except for combining marks like the vowel
  # signs and tone marks of Thai. They're drawn on the character before them, so they join its run
  class ZeroWidthRunsFilter

    # Unicode classes the Thai and Lao vowel am (U+0E33 and U+0EB3) as letters, but they can be
    # drawn on the consonant before them too
    COMBINING_MARKS = /\A[\p{M}\u0E33\u0EB3]+\z/ #: Regexp

    #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
    def self.exclude_zero_width_runs(runs)
      kept = [] #: Array[PDF::Reader::TextRun]
      runs.each do |run|
        base = kept.last
        if run.width != 0
          kept << run
        elsif base && mark_on?(base, run)
          kept[-1] = TextRun.new(
            base.x, base.y, base.width, base.font_size, base.text + run.text, base.rendering_mode
          )
        end
      end
      kept
    end

    # true when run is a combining mark that's drawn on base, or right next to it
    #
    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
    def self.mark_on?(base, run)
      # a broken ToUnicode CMap can result in text that isn't valid UTF-8
      run.text.valid_encoding? && COMBINING_MARKS === run.text &&
        (run.y - base.y).abs < base.font_size &&
        run.x.between?(base.x - base.font_size, base.endx + base.font_size)
    end
  end
end
