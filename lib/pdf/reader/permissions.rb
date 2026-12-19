# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # What an encrypted PDF allows a user to do with it, from the P entry of its
    # encryption dictionary. See PDF 32000-1:2008 section 7.6.3.2, table 22.
    #
    # PDF::Reader doesn't enforce any of these, it only reports them. Documents that
    # aren't encrypted allow everything.
    #
    #   reader = PDF::Reader.new("somefile.pdf")
    #   reader.permissions.copy?  # => false
    #
    class Permissions

      #: (Integer?, Integer?) -> void
      def initialize(flags, revision)
        @flags = flags #: Integer?
        @revision = revision.to_i #: Integer
      end

      # Print the document, possibly at low quality. See print_high_quality?
      #
      #: () -> bool
      def print?
        bit?(3)
      end

      # Print the document at full quality, rather than a degraded version
      #
      #: () -> bool
      def print_high_quality?
        revision_2? ? print? : bit?(12)
      end

      # Change the document's contents in ways other than those covered by annotate?,
      # fill_forms? and assemble?
      #
      #: () -> bool
      def modify?
        bit?(4)
      end

      # Copy or extract text and graphics
      #
      #: () -> bool
      def copy?
        bit?(5)
      end

      # Add or change annotations, and fill in form fields
      #
      #: () -> bool
      def annotate?
        bit?(6)
      end

      # Fill in existing form fields, including signature fields, even when annotate?
      # is false
      #
      #: () -> bool
      def fill_forms?
        revision_2? ? annotate? : bit?(9)
      end

      # Extract text and graphics to support accessibility, such as for a screen reader
      #
      #: () -> bool
      def extract_for_accessibility?
        revision_2? ? copy? : bit?(10)
      end

      # Insert, rotate or delete pages, and create bookmarks or thumbnails, even when
      # modify? is false
      #
      #: () -> bool
      def assemble?
        revision_2? ? modify? : bit?(11)
      end

      private

      # Bits 9 to 12 only exist from revision 3 onwards. Revision 2 documents control
      # the same things with the older bits.
      #
      #: () -> bool
      def revision_2?
        @revision == 2
      end

      # Bit positions are 1-based, as in the spec. P may be stored signed or unsigned,
      # but the low bits are the same either way.
      #
      #: (Integer) -> bool
      def bit?(position)
        flags = @flags
        return true if flags.nil?

        flags[position - 1] == 1
      end

    end
  end
end
