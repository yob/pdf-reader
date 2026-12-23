# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # One field in a PDF's interactive form, like a text box, checkbox or list, with the value
    # someone entered. See PDF 32000-1:2008 section 12.7.
    #
    class FormField

      # The field's fully qualified name as UTF-8: the names of its parent fields and its own,
      # joined with dots, like "address.street"
      #
      #: String
      attr_reader :name

      # The kind of field: :Tx (text), :Btn (checkbox, radio button or push button), :Ch (list
      # or combo box) or :Sig (signature). nil when the field doesn't say
      #
      #: Symbol?
      attr_reader :type

      # The field's value. Text is a UTF-8 String. A checkbox or radio button is the Symbol of
      # the selected option, like :Yes, or :Off when nothing is selected. A list that allows more
      # than one choice can be an Array. nil when the field has no value
      #
      #: (String | Symbol | Array[String | Symbol] | nil)
      attr_reader :value

      # The value the field resets to, in the same form as value. nil when it has none
      #
      #: (String | Symbol | Array[String | Symbol] | nil)
      attr_reader :default_value

      # The choices a list or combo box offers, in order. Keys are the values a choice puts in
      # value, and values are the text shown for it, both as UTF-8. Empty when the field has none
      #
      #: Hash[String, String]
      attr_reader :options

      # The pages the field appears on, counting from 1. Empty when no page shows it
      #
      #: Array[Integer]
      attr_reader :page_numbers

      #: (
      #|   String,
      #|   Symbol?,
      #|   (String | Symbol | Array[String | Symbol] | nil),
      #|   (String | Symbol | Array[String | Symbol] | nil),
      #|   Hash[String, String],
      #|   Integer,
      #|   Array[Integer]
      #| ) -> void
      def initialize(name, type, value, default_value, options, flags, page_numbers)
        @name = name
        @type = type
        @value = value
        @default_value = default_value
        @options = options
        @flags = flags
        @page_numbers = page_numbers
      end

      # True when the user may not change the field's value
      #
      #: () -> bool
      def read_only?
        flag?(1)
      end

      # True when the field must have a value before the form is submitted
      #
      #: () -> bool
      def required?
        flag?(2)
      end

      # True for a checkbox
      #
      #: () -> bool
      def checkbox?
        type == :Btn && !flag?(16) && !flag?(17)
      end

      # True for a set of radio buttons, where choosing one clears the others
      #
      #: () -> bool
      def radio_button?
        type == :Btn && flag?(16) && !flag?(17)
      end

      # True for a push button, which has no value
      #
      #: () -> bool
      def push_button?
        type == :Btn && flag?(17)
      end

      # True for a text field that allows more than one line
      #
      #: () -> bool
      def multiline?
        type == :Tx && flag?(13)
      end

      # True for a text field whose text is hidden as it's typed
      #
      #: () -> bool
      def password?
        type == :Tx && flag?(14)
      end

      # True for a text field whose text is the path of a file to submit with the form
      #
      #: () -> bool
      def file_select?
        type == :Tx && flag?(21)
      end

      # True for a text field whose value is rich text, with formatting
      #
      #: () -> bool
      def rich_text?
        type == :Tx && flag?(26)
      end

      # True for a combo box: a drop-down list
      #
      #: () -> bool
      def combo_box?
        type == :Ch && flag?(18)
      end

      # True for a list box: a scrollable list that shows several options at once
      #
      #: () -> bool
      def list_box?
        type == :Ch && !flag?(18)
      end

      # True for a combo box that also lets the user type a value of their own
      #
      #: () -> bool
      def editable?
        combo_box? && flag?(19)
      end

      # True for a list box that lets the user choose more than one option
      #
      #: () -> bool
      def multi_select?
        type == :Ch && flag?(22)
      end

      private

      # The field flags (Ff) mean different things for each type of field, so callers use the
      # methods above instead. Bit positions are 1-based, as in PDF 32000-1:2008 tables 221, 226,
      # 228 and 230
      #
      #: (Integer) -> bool
      def flag?(position)
        @flags[position - 1] == 1
      end

    end
  end
end
