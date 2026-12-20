# coding: utf-8
# typed: strict
# frozen_string_literal: true

class PDF::Reader
  # Merges the single-character TextRuns drawn on a page into runs of words and
  # sentences, by joining characters that sit next to each other on the same line
  class TextRunMerger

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

    # unicode_scripts: false keeps superscripts and subscripts as the plain characters they're
    # drawn with, instead of their Unicode forms
    #
    #: (Array[PDF::Reader::TextRun], ?unicode_scripts: bool) -> Array[PDF::Reader::TextRun]
    def self.merge(runs, unicode_scripts: true)
      lines = group_into_lines(runs)
      line_of = line_numbers(lines)
      by_x = runs.sort_by(&:x)
      merged = lines.flat_map { |chars|
        sorted = chars.sort_by { |char| [char.x, -char.y] }
        group_chars_into_runs(sorted, by_x, line_of, unicode_scripts)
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
    #|   Hash[PDF::Reader::TextRun, Integer],
    #|   bool
    #| ) -> Array[PDF::Reader::TextRun]
    def self.group_chars_into_runs(chars, by_x, line_of, unicode_scripts)
      runs = [] #: Array[PDF::Reader::TextRun]
      # the superscripts and subscripts in each run, as [start, length, Unicode forms]
      scripts = {} #: Hash[Integer, Array[[Integer, Integer, Hash[String, String]]]]
      # a line can hold text on more than one baseline, like two lines of small text beside
      # one line of large text, so each character joins the latest run it can merge with
      open = [] #: Array[Integer]
      chars.each do |char|
        if (i = merge_target(runs, open, char, by_x, line_of))
          run = runs.fetch(i)
          runs[i] = run + char
          record_script(scripts[i] ||= [], run, char, runs.fetch(i))
        else
          open << runs.size
          runs << char
        end
      end
      return runs unless unicode_scripts

      runs.each_with_index.map { |run, i| with_unicode_scripts(run, scripts.fetch(i, [])) }
    end

    # the index of the latest run in open that char can merge with
    #
    #: (
    #|   Array[PDF::Reader::TextRun],
    #|   Array[Integer],
    #|   PDF::Reader::TextRun,
    #|   Array[PDF::Reader::TextRun],
    #|   Hash[PDF::Reader::TextRun, Integer]
    #| ) -> Integer?
    def self.merge_target(runs, open, char, by_x, line_of)
      # runs that end too far left of this character can't merge with anything after it
      open.select! { |i| runs.fetch(i).endx + runs.fetch(i).font_size >= char.x }
      k = open.rindex { |i|
        run = runs.fetch(i)
        run.mergable?(char) && !gap_occupied?(run, char, by_x, line_of)
      }
      k && open.fetch(k)
    end

    # When merged is run + char and one of them is a superscript or subscript of the other,
    # note where it sits in merged's text
    #
    #: (
    #|   Array[[Integer, Integer, Hash[String, String]]],
    #|   PDF::Reader::TextRun,
    #|   PDF::Reader::TextRun,
    #|   PDF::Reader::TextRun
    #| ) -> void
    def self.record_script(scripts, run, char, merged)
      if char.font_size < merged.font_size && (forms = script_forms(char, merged))
        add_script(scripts, merged.text.length - char.text.length, char.text.length, forms)
      elsif run.font_size < merged.font_size && (forms = script_forms(run, merged))
        # the run so far was a superscript or subscript in front of its text, like a
        # footnote marker
        scripts.replace([[0, run.text.length, forms]])
      end
    end

    # add a superscript or subscript, joining it to the one before when they're contiguous
    #
    #: (
    #|   Array[[Integer, Integer, Hash[String, String]]],
    #|   Integer,
    #|   Integer,
    #|   Hash[String, String]
    #| ) -> void
    def self.add_script(scripts, start, length, forms)
      last = scripts.last
      if last && last[0] + last[1] == start && last[2].equal?(forms)
        last[1] += length
      else
        scripts << [start, length, forms]
      end
    end

    # the Unicode forms to use for text that's raised or lowered from base's baseline.
    # Superscripts are usually raised by a third of the font size or more, and subscripts
    # lowered by at least a seventh. Text that's only slightly off the baseline, like a
    # glyph from another font, isn't either
    #
    #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> Hash[String, String]?
    def self.script_forms(text, base)
      offset = (text.y - base.y) / base.font_size.to_f
      if offset >= 0.25
        SUPERSCRIPTS
      elsif offset <= -0.12
        SUBSCRIPTS
      end
    end

    # replace each superscript and subscript in run with its Unicode forms, when Unicode has
    # a form for every character in it
    #
    #: (
    #|   PDF::Reader::TextRun,
    #|   Array[[Integer, Integer, Hash[String, String]]]
    #| ) -> PDF::Reader::TextRun
    def self.with_unicode_scripts(run, scripts)
      text = run.text.dup
      scripts.reverse_each do |start, length, forms|
        if (unicode = unicode_forms(text[start, length].to_s, forms))
          text[start, length] = unicode
        end
      end
      return run if text == run.text

      TextRun.new(run.x, run.y, run.width, run.font_size, text, run.rendering_mode)
    end

    # script in its Unicode forms, or nil when Unicode doesn't have a form for every character
    #
    #: (String, Hash[String, String]) -> String?
    def self.unicode_forms(script, forms)
      chars = script.chars
      chars.map { |c| forms.fetch(c) }.join if chars.all? { |c| forms.key?(c) }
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
