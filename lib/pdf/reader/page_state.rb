# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'pdf/reader/transformation_matrix'

class PDF::Reader
    # encapsulates logic for tracking graphics state as the instructions for
    # a single page are processed. Most of the public methods correspond
    # directly to PDF operators.
    class PageState

      DEFAULT_GRAPHICS_STATE = {
        :char_spacing   => 0,
        :word_spacing   => 0,
        :h_scaling      => 1.0,
        :text_leading   => 0,
        :text_font      => nil,
        :text_font_size => 0,
        :text_mode      => 0,
        :text_rise      => 0,
        :text_knockout  => 0
      } #: Hash[Symbol, Numeric | nil]

      # Limits on drawing form XObjects, to stop a small PDF keeping text extraction busy for
      # hours (GHSA-ch63-h7wf-rxf2). A form that draws the next form twice doubles the work for
      # every level of nesting, so the count of forms drawn on a page is what bounds the work. The
      # nesting limit stops a form that draws itself before it overflows the stack.
      MAX_FORM_XOBJECTS_DRAWN = 50_000 #: Integer
      MAX_FORM_XOBJECT_NESTING = 32 #: Integer

      # starting a new page
      #: (untyped) -> void
      def initialize(page)
        @page          = page
        @cache         = page.cache #: PDF::Reader::ObjectCache | Hash[untyped, untyped]
        @objects       = page.objects #: PDF::Reader::ObjectHash
        @font_stack    = [build_fonts(page.fonts)] #: Array[Hash[Symbol, PDF::Reader::Font]]
        @xobject_stack = [page.xobjects] #: Array[Hash[Symbol, PDF::Reader::Stream]]
        @cs_stack      = [page.color_spaces] #: Array[Hash[Symbol, untyped]]
        @stack         = [DEFAULT_GRAPHICS_STATE.dup] #: Array[Hash[Symbol, untyped]]
        @forms_drawn   = 0 #: Integer
        @font_size = nil #: Numeric?
        @text_rendering_matrix = nil #: PDF::Reader::TransformationMatrix?
        state[:ctm]  = identity_matrix

        # These are only valid when inside a `BT` block and we re-initialize them on each
        # `BT`. However, we need the instance variables set so PDFs with the text operators
        # out order don't trigger NoMethodError when these are nil
        @text_matrix      = identity_matrix #: PDF::Reader::TransformationMatrix
        @text_line_matrix = identity_matrix #: PDF::Reader::TransformationMatrix
      end

      #####################################################
      # Graphics State Operators
      #####################################################

      # Clones the current graphics state and push it onto the top of the stack.
      # Any changes that are subsequently made to the state can then by reversed
      # by calling restore_graphics_state.
      #
      #: () -> untyped
      def save_graphics_state
        @stack.push clone_state
      end

      # Restore the state to the previous value on the stack.
      #
      # Some PDFs have more Q operators than q operators. Viewers ignore the extra ones, so we
      # keep the page's own state at the bottom of the stack
      #
      #: () -> untyped
      def restore_graphics_state
        @stack.pop if @stack.size > 1
      end

      #####################################################
      # Matrix Operators
      #####################################################

      # update the current transformation matrix.
      #
      # If the CTM is currently undefined, just store the new values.
      #
      # If there's an existing CTM, then multiply the existing matrix
      # with the new matrix to form the updated matrix.
      #
      #: (Numeric, Numeric, Numeric, Numeric, Numeric, Numeric) -> void
      def concatenate_matrix(a, b, c, d, e, f)
        if state[:ctm]
          ctm = state[:ctm]
          state[:ctm] = TransformationMatrix.new(a,b,c,d,e,f).multiply!(
            ctm.a, ctm.b,
            ctm.c, ctm.d,
            ctm.e, ctm.f
          )
        else
          state[:ctm] = TransformationMatrix.new(a,b,c,d,e,f)
        end
        @text_rendering_matrix = nil # invalidate cached value
      end

      #####################################################
      # Text Object Operators
      #####################################################

      #: () -> void
      def begin_text_object
        @text_matrix      = identity_matrix
        @text_line_matrix = identity_matrix
        @font_size = nil
      end

      #: () -> void
      def end_text_object
        # don't need to do anything
      end

      #####################################################
      # Text State Operators
      #####################################################

      #: (Numeric) -> void
      def set_character_spacing(char_spacing)
        state[:char_spacing] = char_spacing
      end

      #: (Numeric) -> void
      def set_horizontal_text_scaling(h_scaling)
        state[:h_scaling] = h_scaling / 100.0
      end

      #: (Symbol?, Numeric) -> void
      def set_text_font_and_size(label, size)
        state[:text_font]      = label
        state[:text_font_size] = size
        @font_size = @text_rendering_matrix = nil # invalidate cached value
      end

      #: () -> Numeric
      def font_size
        @font_size ||= begin
                         trm = text_rendering_matrix
                         baseline = Math.hypot(trm.a.to_f, trm.b.to_f)
                         if baseline.zero?
                           Math.hypot(trm.c.to_f, trm.d.to_f).round(10)
                         else
                           # the height of the text at a right angle to its baseline, so that it
                           # is the same at any rotation and isn't changed by a slant
                           (((trm.a * trm.d) - (trm.b * trm.c)) / baseline).abs.round(10)
                         end
                       end
      end

      #: (Numeric) -> void
      def set_text_leading(leading)
        state[:text_leading] = leading
      end

      #: (Numeric) -> void
      def set_text_rendering_mode(mode)
        state[:text_mode] = mode
      end

      #: (Numeric) -> void
      def set_text_rise(rise)
        state[:text_rise] = rise
      end

      #: (Numeric) -> void
      def set_word_spacing(word_spacing)
        state[:word_spacing] = word_spacing
      end

      #####################################################
      # Text Positioning Operators
      #####################################################

      #: (Numeric, Numeric) -> void
      def move_text_position(x, y) # Td
        @text_line_matrix.prepend_translation!(x, y)
        @text_matrix = @text_line_matrix.dup
        @font_size = @text_rendering_matrix = nil # invalidate cached value
      end

      #: (Numeric, Numeric) -> void
      def move_text_position_and_set_leading(x, y) # TD
        set_text_leading(-1 * y)
        move_text_position(x, y)
      end

      #: (Numeric, Numeric, Numeric, Numeric, Numeric, Numeric) -> void
      def set_text_matrix_and_text_line_matrix(a, b, c, d, e, f) # Tm
        @text_matrix = TransformationMatrix.new(
          a, b,
          c, d,
          e, f
        )
        @text_line_matrix = @text_matrix.dup
        @font_size = @text_rendering_matrix = nil # invalidate cached value
      end

      #: () -> void
      def move_to_start_of_next_line # T*
        move_text_position(0, -state[:text_leading])
      end

      #####################################################
      # Text Showing Operators
      #####################################################

      #: (Array[untyped]) -> void
      def show_text_with_positioning(params) # TJ
        # TODO record position changes in state here
      end

      #: (String) -> void
      def move_to_next_line_and_show_text(str) # '
        move_to_start_of_next_line
      end

      #: (Numeric, Numeric, String) -> void
      def set_spacing_next_line_show_text(aw, ac, string) # "
        set_word_spacing(aw)
        set_character_spacing(ac)
        move_to_next_line_and_show_text(string)
      end

      #####################################################
      # XObjects
      #####################################################
      #: (Symbol?) ?{ (PDF::Reader::FormXObject | PDF::Reader::Stream) -> void } -> void
      def invoke_xobject(label, &block)
        save_graphics_state
        xobject = find_xobject(label)

        raise MalformedPDFError, "XObject #{label} not found" if xobject.nil?
        apply_xobject_matrix(xobject)

        if xobject.hash[:Subtype] == :Form
          @forms_drawn += 1
          if @forms_drawn > MAX_FORM_XOBJECTS_DRAWN
            raise MalformedPDFError, "page draws more than #{MAX_FORM_XOBJECTS_DRAWN} form XObjects"
          end
          # the page's own xobjects are at the bottom of the stack, then one per form being drawn
          if @xobject_stack.size > MAX_FORM_XOBJECT_NESTING
            raise MalformedPDFError,
                  "form XObjects nested more than #{MAX_FORM_XOBJECT_NESTING} deep"
          end

          form = PDF::Reader::FormXObject.new(@page, xobject, :cache => @cache)
          @font_stack.unshift(form.font_objects)
          @xobject_stack.unshift(form.xobjects)
          yield form if block_given?
          @font_stack.shift
          @xobject_stack.shift
        else
          yield xobject if block_given?
        end

        restore_graphics_state
      end

      #####################################################
      # Public Visible State
      #####################################################

      # transform x and y co-ordinates from the current user space to the
      # underlying device space.
      #
      # Deprecated. Prefer ctm_transform_point()
      #
      #: (Numeric, Numeric) -> [Numeric]
      def ctm_transform(x, y)
        # TODO print a deprecation warning
        res = ctm_transform_point(x, y)
        [
          res.x,
          res.y
        ]
      end

      # transform x and y co-ordinates from the current user space to the
      # underlying device space.
      #
      # Recommended usage:
      #
      #     ctm_transform_point(Point.new(0,1))
      #
      # Also supported:
      #
      #     ctm_transform_point(0,1)
      #
      #: (PDF::Reader::Point | Numeric, ?Numeric) -> PDF::Reader::Point
      def ctm_transform_point(pt, opt_y = -1)
        unless pt.is_a?(Point)
          pt = Point.new(pt.to_i, opt_y.to_i)
        end
        Point.new(
          (ctm.a * pt.x) + (ctm.c * pt.y) + (ctm.e),
          (ctm.b * pt.x) + (ctm.d * pt.y) + (ctm.f)
        )
      end

      # transform x and y co-ordinates from the current text space to the
      # underlying device space.
      #
      # Deprecated. Prefer trm_transform_point()
      #
      #: (Numeric, Numeric) -> Array[Numeric]
      def trm_transform(x, y)
        # TODO print a deprecation warning
        res = trm_transform_point(x, y)
        [
          res.x,
          res.y
        ]
      end

      # transform x and y co-ordinates from the current text space to the
      # underlying device space.
      #
      # Recommended usage:
      #
      #     trm_transform_point(Point.new(0,1))
      #
      # Also supported:
      #
      #     trm_transform_point(0,1)
      #
      # transforming (0,0) is a really common case, so optimise for it to
      # avoid unnecessary object allocations
      #
      #: (PDF::Reader::Point | Numeric, ?Numeric) -> PDF::Reader::Point
      def trm_transform_point(pt, opt_y = -1)
        unless pt.is_a?(Point)
          pt = Point.new(pt.to_i, opt_y.to_i)
        end

        trm = text_rendering_matrix
        if pt.x == 0 && pt.y == 0
          Point.new(trm.e, trm.f)
        else
          Point.new(
            (trm.a * pt.x) + (trm.c * pt.y) + (trm.e),
            (trm.b * pt.x) + (trm.d * pt.y) + (trm.f)
          )
        end
      end

      #: () -> PDF::Reader::Font?
      def current_font
        find_font(state[:text_font])
      end

      # the text rendering mode set by the Tr operator (PDF 32000-1:2008 section 9.3.6)
      #: () -> Integer
      def text_rendering_mode
        # set_text_rendering_mode accepts any Numeric, so a malformed 3.0 Tr stores a Float
        TypeCheck.cast_to_int!(state[:text_mode])
      end

      # the horizontal scaling set by the Tz operator, as a fraction where 1.0 is unscaled (PDF
      # 32000-1:2008 section 9.3.4)
      #: () -> Numeric
      def horizontal_scaling
        state[:h_scaling]
      end

      #: (Symbol?) -> PDF::Reader::Font?
      def find_font(label)
        return nil if label.nil?

        dict = @font_stack.detect { |fonts|
          fonts.has_key?(label)
        }
        dict ? dict[label] : nil
      end

      #: (Symbol?) -> untyped
      def find_color_space(label)
        return nil if label.nil?

        dict = @cs_stack.detect { |colorspaces|
          colorspaces.has_key?(label)
        }
        dict ? dict[label] : nil
      end

      #: (Symbol?) -> PDF::Reader::Stream?
      def find_xobject(label)
        return nil if label.nil?

        dict = @xobject_stack.detect { |xobjects|
          xobjects.has_key?(label)
        }
        dict ? dict[label] : nil
      end

      # when save_graphics_state is called, we need to push a new copy of the
      # current state onto the stack. That way any modifications to the state
      # will be undone once restore_graphics_state is called.
      #
      #: () -> Integer
      def stack_depth
        @stack.size
      end

      # This returns a deep clone of the current state, ensuring changes are
      # keep separate from earlier states.
      #
      # Marshal is used to round-trip the state through a string to easily
      # perform the deep clone. Kinda hacky, but effective.
      #
      #: () -> Hash[Symbol, untyped]
      def clone_state
        TypeCheck.cast_to_pdf_dict!(Marshal.load(Marshal.dump(state)))
      end

      # after each glyph is painted onto the page the text matrix must be
      # modified. There's no defined operator for this, but depending on
      # the use case some receivers may need to mutate the state with this
      # while walking a page.
      #
      # NOTE: some of the variable names in this method are obscure because
      #       they mirror variable names from the PDF spec
      #
      # NOTE: see Section 9.4.4, PDF 32000-1:2008, pp 252
      #
      # Arguments:
      #
      # w0 - the glyph width in *text space*. This generally means the width
      #      in glyph space should be divded by 1000 before being passed to
      #      this function
      # tj - any kerning that should be applied to the text matrix before the
      #      following glyph is painted. This is usually the numeric arguments
      #      in the array passed to a TJ operator
      # word_boundary - a boolean indicating if a word boundary was just
      #                 reached. Depending on the current state extra space
      #                 may need to be added
      #
      #: (Numeric, Numeric, bool) -> void
      def process_glyph_displacement(w0, tj, word_boundary)
        fs = state[:text_font_size]
        tc = state[:char_spacing]
        if word_boundary
          tw = state[:word_spacing]
        else
          tw = 0
        end
        th = state[:h_scaling]
        # optimise the common path to reduce Float allocations
        if th == 1 && tj == 0 && tc == 0 && tw == 0
          tx = w0 * fs
        elsif tj != 0
          # don't apply spacing to TJ displacement
          tx = (w0 - (tj/1000.0)) * fs * th
        else
          # apply horizontal scaling to spacing values but not font size
          tx = ((w0 * fs) + tc + tw) * th
        end
        # TODO: support ty > 0
        ty = 0
        @text_matrix.prepend_translation!(tx, ty)
        @text_rendering_matrix = nil # invalidate cached value
        # we used to invalidate @font_size here too, but it's not required
        # font_size depends only on trm.a/b/c/d (scale/rotation), not trm.e/f (translation),
        # so it remains valid after a glyph displacement and does not need invalidation
      end

      private

      # used for many and varied text positioning calculations. We potentially
      # need to access the results of this method many times when working with
      # text, so memoize it
      #
      #: () -> PDF::Reader::TransformationMatrix
      def text_rendering_matrix
        @text_rendering_matrix ||= begin
          state_matrix = TransformationMatrix.new(
            state[:text_font_size] * state[:h_scaling], 0,
            0, state[:text_font_size],
            0, state[:text_rise]
          )
          state_matrix.multiply!(
            @text_matrix.a, @text_matrix.b,
            @text_matrix.c, @text_matrix.d,
            @text_matrix.e, @text_matrix.f
          )
          state_matrix.multiply!(
            ctm.a, ctm.b,
            ctm.c, ctm.d,
            ctm.e, ctm.f
          )
        end
      end

      # The Matrix comes straight from the PDF, so unlike the operands of a cm operator it hasn't
      # been through ValidatingReceiver
      #
      #: (PDF::Reader::Stream) -> void
      def apply_xobject_matrix(xobject)
        matrix = @objects.deref_array_of_numbers(xobject.hash[:Matrix])
        return if matrix.nil?
        raise MalformedPDFError, "XObject Matrix must have 6 numbers" if matrix.size != 6

        concatenate_matrix(
          matrix.fetch(0), matrix.fetch(1),
          matrix.fetch(2), matrix.fetch(3),
          matrix.fetch(4), matrix.fetch(5)
        )
      end

      # return the current transformation matrix
      #
      #: () -> PDF::Reader::TransformationMatrix
      def ctm
        state[:ctm]
      end

      # restore_graphics_state never pops the page's own state, so the stack is never empty
      #
      #: () -> Hash[Symbol, untyped]
      def state
        @stack.fetch(-1)
      end

      # wrap the raw PDF Font objects in handy ruby Font objects.
      #
      #: (Hash[Symbol, untyped]) -> Hash[Symbol, PDF::Reader::Font]
      def build_fonts(raw_fonts)
        wrapped_fonts = raw_fonts.map { |label, font|
          [label, PDF::Reader::Font.new(@objects, @objects.deref_hash(font) || {})]
        }

        ::Hash[wrapped_fonts]
      end

      #####################################################
      # Low-level Matrix Operations
      #####################################################

      # This class uses 3x3 matrices to represent geometric transformations
      # These matrices are represented by arrays with 9 elements
      # The array [a,b,c,d,e,f,g,h,i] would represent a matrix like:
      #   a b c
      #   d e f
      #   g h i

      #: () -> PDF::Reader::TransformationMatrix
      def identity_matrix
        TransformationMatrix.new(1, 0,
                                 0, 1,
                                 0, 0)
      end

    end
end
