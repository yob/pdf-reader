# coding: utf-8
# typed: true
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

      SPACE = " " #: String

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

      # starting a new page
      def page=(page)
        @state = PageState.new(page)
        @page = page
        @content = []
        @characters = []
        @actual_text = nil
        @actual_text_consumed = false
      end

      def runs(opts = {})
        runs = @characters

        if rect = opts.fetch(:rect, @page.rectangles[:CropBox])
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
          runs = merge_runs(runs)
          # spaces only matter between words, so drop the ones that didn't merge into a run
          runs = runs.reject { |run| run.text.strip.empty? }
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
        mediabox = @page.rectangles[:MediaBox]
        PageLayout.new(runs, mediabox).to_s
      end

      #####################################################
      # Text Showing Operators
      #####################################################
      # record text that is drawn on the page
      def show_text(string) # Tj (AWAY)
        internal_show_text(string)
      end

      def show_text_with_positioning(params) # TJ [(A) 120 (WA) 20 (Y)]
        params.each do |arg|
          if arg.is_a?(String)
            internal_show_text(arg)
          elsif arg.is_a?(Numeric)
            @state.process_glyph_displacement(0, arg, false)
          else
            # skip it
          end
        end
      end

      def move_to_next_line_and_show_text(str) # '
        @state.move_to_start_of_next_line
        show_text(str)
      end

      def set_spacing_next_line_show_text(aw, ac, string) # "
        @state.set_word_spacing(aw)
        @state.set_character_spacing(ac)
        move_to_next_line_and_show_text(string)
      end

      #####################################################
      # Marked Content
      #####################################################
      def begin_marked_content_with_pl(tag, properties)
        if properties.is_a?(Hash) && properties[:ActualText]
          @actual_text = properties[:ActualText]
          @actual_text_consumed = false
        end
      end

      def end_marked_content
        @actual_text = nil
        @actual_text_consumed = false
      end

      #####################################################
      # XObjects
      #####################################################
      def invoke_xobject(label)
        @state.invoke_xobject(label) do |xobj|
          case xobj
          when PDF::Reader::FormXObject then
            xobj.walk(self)
          end
        end
      end

      private

      #: (String) -> void
      def internal_show_text(string)
        PDF::Reader::Error.validate_type_as_malformed(string, "string", String)
        if @state.current_font.nil?
          raise PDF::Reader::MalformedPDFError, "current font is invalid"
        end
        glyphs = @state.current_font.unpack(string)
        glyphs.each_with_index do |glyph_code, index|
          # paint the current glyph
          bl = @state.trm_transform_point(Point::ZERO_ZERO)
          text_origin = apply_rotation(bl)

          utf8_chars = @state.current_font.to_utf8(glyph_code)

          # Use ActualText from marked content if available (PDF 32000-1 §14.9.4).
          # ActualText replaces all text within a BDC/EMC span.
          if @actual_text
            if !@actual_text_consumed
              text = @actual_text
              utf8_chars = PDF::Reader::EncodingUtils.string_to_utf8(text)
              @actual_text_consumed = true
            else
              utf8_chars = ""
            end
          end

          # apply to glyph displacment for the current glyph so the next
          # glyph will appear in the correct position
          glyph_width = @state.current_font.glyph_width_in_text_space(glyph_code)
          th = @state.horizontal_scaling
          scaled_glyph_width = glyph_width * @state.font_size * th
          @characters << TextRun.new(
            text_origin.x, text_origin.y, scaled_glyph_width, @state.font_size, utf8_chars,
            @state.text_rendering_mode
          )
          @state.process_glyph_displacement(glyph_width, 0, utf8_chars == SPACE)
        end
      end

      #: (Point) -> Point
      def apply_rotation(pt)
        if @page.rotate == 90
          Point.new(pt.y, pt.x * -1)
        elsif @page.rotate == 180
          Point.new(pt.x * -1, pt.y * -1)
        elsif @page.rotate == 270
          Point.new(pt.y * -1, pt.x)
        else
          pt
        end
      end

      # take a collection of TextRun objects and merge any that are in close
      # proximity
      #
      #: (Array[PDF::Reader::TextRun]) -> Array[PDF::Reader::TextRun]
      def merge_runs(runs)
        lines = [] #: Array[Array[PDF::Reader::TextRun]]
        runs.sort.each do |char|
          line = lines.last
          if line && line.fetch(0).same_baseline?(char)
            line << char
          else
            lines << [char]
          end
        end
        lines.flat_map { |chars|
          group_chars_into_runs(chars.sort_by { |char| [char.x, -char.y] })
        }.sort
      end

      def group_chars_into_runs(chars)
        chars.each_with_object([]) do |char, runs|
          if runs.empty?
            runs << char
          elsif runs.last.mergable?(char)
            runs[-1] = runs.last + char
          else
            runs << char
          end
        end
      end

    end
  end
end
