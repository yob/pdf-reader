# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'forwardable'
require 'pdf/reader/page_layout'

module PDF
  class Reader

    # Builds a UTF-8 string of all the text on a single page by processing all
    # the operaters in a content stream.
    #
    class PageTextReceiver
      extend Forwardable

      SPACE_CODE = 32 #: Integer

      #: untyped
      attr_reader :state

      #: untyped
      attr_reader :options

      ########## BEGIN FORWARDERS ##########
      # Graphics State Operators
      def_delegators :@state, :save_graphics_state, :restore_graphics_state

      # Matrix Operators
      def_delegators :@state, :concatenate_matrix

      # Text Object Operators
      def_delegators :@state, :begin_text_object, :end_text_object

      # Text State Operators
      def_delegators :@state, :set_character_spacing, :set_horizontal_text_scaling
      def_delegators :@state, :set_text_font_and_size, :font_size
      def_delegators :@state, :set_text_leading, :set_text_rendering_mode
      def_delegators :@state, :set_text_rise, :set_word_spacing

      # Text Positioning Operators
      def_delegators :@state, :move_text_position, :move_text_position_and_set_leading
      def_delegators :@state, :set_text_matrix_and_text_line_matrix, :move_to_start_of_next_line
      ##########  END FORWARDERS  ##########

      #: () -> void
      def initialize
        @state = nil #: PDF::Reader::PageState?
        @page = nil #: PDF::Reader::Page?
        @content = nil #: Array[untyped]?
        @characters = [] #: Array[PDF::Reader::TextRun]
        @actual_text = nil #: String?
        @actual_text_index = nil #: Integer?
        @actual_text_blank = false #: bool
        @options = nil #: untyped
      end

      # starting a new page
      #: (PDF::Reader::Page) -> void
      def page=(page)
        @state = PageState.new(page)
        @page = page
        @content = []
        @characters = []
        @actual_text = nil
        @actual_text_index = nil
      end

      #: (?Hash[Symbol, untyped]) -> Array[PDF::Reader::TextRun]
      def runs(opts = {})
        runs = @characters

        if rect = opts.fetch(:rect, current_page.rectangles[:CropBox])
          runs = BoundingRectangleRunsFilter.runs_within_rect(runs, rect)
        end

        # off by default, because OCR'd scans keep their only text in an invisible layer
        if opts.fetch(:skip_invisible, false)
          runs = runs.select(&:visible?)
        end

        if opts.fetch(:skip_zero_width, true)
          runs = ZeroWidthRunsFilter.exclude_zero_width_runs(runs)
        end

        if opts.fetch(:skip_overlapping, true)
          runs = OverlappingRunsFilter.exclude_redundant_runs(runs)
        end

        runs = NoTextFilter.exclude_empty_strings(runs)

        if opts.fetch(:merge, true)
          runs = TextRunMerger.merge(runs)
        end

        if (only_filter = opts.fetch(:only, nil))
          runs = AdvancedTextRunFilter.only(runs, only_filter)
        end

        if (exclude_filter = opts.fetch(:exclude, nil))
          runs = AdvancedTextRunFilter.exclude(runs, exclude_filter)
        end

        runs
      end

      # deprecated
      #: () -> String
      def content
        mediabox = current_page.rectangles.fetch(:MediaBox)
        PageLayout.new(runs, mediabox).to_s
      end

      #####################################################
      # Text Showing Operators
      #####################################################
      # record text that is drawn on the page
      #: (String) -> void
      def show_text(string) # Tj (AWAY)
        internal_show_text(string)
      end

      #: (Array[untyped]) -> void
      def show_text_with_positioning(params) # TJ [(A) 120 (WA) 20 (Y)]
        params.each do |arg|
          if arg.is_a?(String)
            internal_show_text(arg)
          elsif arg.is_a?(Numeric)
            current_state.process_glyph_displacement(0, arg, false)
          else
            # skip it
          end
        end
      end

      #: (String) -> void
      def move_to_next_line_and_show_text(str) # '
        current_state.move_to_start_of_next_line
        show_text(str)
      end

      #: (Numeric, Numeric, String) -> void
      def set_spacing_next_line_show_text(aw, ac, string) # "
        current_state.set_word_spacing(aw)
        current_state.set_character_spacing(ac)
        move_to_next_line_and_show_text(string)
      end

      #####################################################
      # Marked Content
      #####################################################
      #: (Symbol?, untyped) -> void
      def begin_marked_content_with_pl(tag, properties)
        actual_text = properties[:ActualText] if properties.is_a?(Hash)
        if actual_text.is_a?(String)
          # convert and check the text once per span. Doing it for each glyph made the work the
          # length of the text times the number of glyphs, so a tiny compressed file could take
          # minutes
          @actual_text = PDF::Reader::EncodingUtils.string_to_utf8(actual_text)
          @actual_text_blank = @actual_text.strip.empty?
          @actual_text_index = nil
        end
      end

      #: () -> void
      def end_marked_content
        @actual_text = nil
        @actual_text_index = nil
      end

      #####################################################
      # XObjects
      #####################################################
      #: (Symbol?) -> void
      def invoke_xobject(label)
        current_state.invoke_xobject(label) do |xobj|
          case xobj
          when PDF::Reader::FormXObject then
            xobj.walk(self)
          end
        end
      end

      private

      # Page#walk calls page= before any operators, so these are only nil when the receiver is
      # used without a page
      #
      #: () -> PDF::Reader::PageState
      def current_state
        state = @state
        raise ArgumentError, "page= must be called before processing operators" if state.nil?

        state
      end

      #: () -> PDF::Reader::Page
      def current_page
        page = @page
        raise ArgumentError, "page= must be called before processing operators" if page.nil?

        page
      end

      #: (String) -> void
      def internal_show_text(string)
        PDF::Reader::Error.validate_type_as_malformed(string, "string", String)
        state = current_state
        font = state.current_font
        if font.nil?
          raise PDF::Reader::MalformedPDFError, "current font is invalid"
        end
        codes = font.unpack(string)
        codes.each_with_index do |code, index|
          # paint the current glyph
          bl = state.trm_transform_point(Point::ZERO_ZERO)
          text_origin = apply_rotation(bl)

          # apply to glyph displacment for the current glyph so the next
          # glyph will appear in the correct position
          # a font with a negative glyph width is malformed, and a negative width would make a
          # TextRun that ends before it starts. Treat the glyph as zero width
          glyph_width = [font.glyph_width_in_text_space(code), 0].max
          # a negative scaling mirrors the glyphs, but run widths must stay positive like
          # font_size. Generators pair -100 Tz with a flipped CTM or font size to draw normal text
          th = state.horizontal_scaling.abs
          scaled_glyph_width = glyph_width * state.font_size * th

          # ActualText replaces all the glyphs in a BDC/EMC span (PDF 32000-1 §14.9.4)
          utf8_chars = @actual_text || font.to_utf8(code)
          add_run(TextRun.new(
            text_origin.x, text_origin.y, scaled_glyph_width, state.font_size, utf8_chars,
            state.text_rendering_mode
          ))
          state.process_glyph_displacement(glyph_width, 0, word_space?(font, code))
        end
      end

      # In ActualText, the first glyph's run holds the text, and the other glyphs widen it, or
      # they'd leave a gap that looks like a space. Text that's only whitespace, like a tab drawn
      # as dots, should stay a gap
      #
      #: (PDF::Reader::TextRun) -> void
      def add_run(run)
        if (index = @actual_text_index)
          base = @characters.fetch(index)
          if same_line?(base, run) && run.endx > base.endx && !@actual_text_blank
            @characters[index] = TextRun.new(
              base.x, base.y, run.endx - base.x, base.font_size, base.text, base.rendering_mode
            )
          end
        else
          @actual_text_index = @characters.size if @actual_text
          @characters << run
        end
      end

      #: (PDF::Reader::TextRun, PDF::Reader::TextRun) -> bool
      def same_line?(run, other)
        other.y <= run.endy && other.endy >= run.y
      end

      # Word spacing depends on the character code in the string. Applying word
      # spacing when processing glyph positions only applies to single byte glyphs,
      # which in most cases means simple fonts (Type1, TrueType, Type3). Type0 fonts
      # can have a mix of single and multibyte glyphs, but for now we'll just skip
      # Type0. In the future we could make this more correct by handling single
      # byte glyphs in Type0
      #
      #: (PDF::Reader::Font, Integer) -> bool
      def word_space?(font, code)
        code == SPACE_CODE && font.subtype != :Type0
      end

      #: (Point) -> Point
      def apply_rotation(pt)
        page = current_page
        if page.rotate == 90
          Point.new(pt.y, pt.x * -1)
        elsif page.rotate == 180
          Point.new(pt.x * -1, pt.y * -1)
        elsif page.rotate == 270
          Point.new(pt.y * -1, pt.x)
        else
          pt
        end
      end

    end
  end
end
