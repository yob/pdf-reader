# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'forwardable'

class PDF::Reader
  # A Hash-like object that wraps the array of glyph widths in a CID font
  # and gives us a nice way to query it for specific widths.
  #
  # there are two ways to calculate a cidfont_glyph_width, that are defined
  # in Section 9.7.4.3 PDF 32000-1:2008 pp 271, the differences are remarked
  # on below. because of these difference that may be contained within the
  # same array, it is a bit difficult to parse this array.
  #
  # Ranges in the second form are stored as-is rather than expanded into one
  # entry per CID, so a hostile range like 0 2000000000 500 costs no more than
  # a small one. When entries overlap, the last one in the array wins.
  class CidWidths

    #: (Numeric, Array[Numeric]) -> void
    def initialize(default, array)
      @default = default
      @singles = {} #: Hash[Integer, [Numeric, Integer]]
      @ranges = [] #: Array[[Integer, Integer, Numeric, Integer]]
      @lookups = {} #: Hash[Integer, Numeric?]
      parse_array(array.dup)
    end

    #: (Integer) -> Numeric
    def [](cid)
      width = lookup(cid)
      width.nil? ? @default : width
    end

    #: (Integer, *untyped) ?{ (Integer) -> untyped } -> untyped
    def fetch(cid, *args, &block)
      width = lookup(cid)
      return width unless width.nil?

      undefined = {} #: untyped
      undefined.fetch(cid, *args, &block)
    end

    private

    # The explicit width for cid, or nil when the array doesn't mention it.
    # Results are cached so a font with many ranges is scanned once per CID,
    # not once per glyph drawn.
    #
    #: (Integer) -> Numeric?
    def lookup(cid)
      return @lookups[cid] if @lookups.key?(cid)

      single = @singles[cid]
      range = @ranges.reverse_each.find { |first, final, _, _| cid >= first && cid <= final }
      @lookups[cid] = if single && (range.nil? || single[1] > range[3])
        single[0]
      elsif range
        range[2]
      end
    end

    #: (Array[untyped]) -> void
    def parse_array(array)
      params = []
      position = 0
      while array.size > 0
        params << array.shift

        if params.size == 2 && params.last.is_a?(Array)
          parse_first_form(TypeCheck.cast_to_int!(params.first), Array(params.last), position)
          params = []
        elsif params.size == 3
          parse_second_form(
            TypeCheck.cast_to_int!(params[0]),
            TypeCheck.cast_to_int!(params[1]),
            TypeCheck.cast_to_numeric!(params[2]),
            position
          )
          params = []
        end
        position += 1
      end
    end

    # this is the form 10 [234 63 234 346 47 234] where width of index 10 is
    # 234, index 11 is 63, etc
    #
    #: (Integer, Array[untyped], Integer) -> void
    def parse_first_form(first, widths, position)
      widths.each_with_index do |glyph_width, index|
        @singles[first + index] = [TypeCheck.cast_to_numeric!(glyph_width), position]
      end
    end

    # this is the form 10 20 123 where all index between 10 and 20 have width 123
    #
    #: (Integer, Integer, Numeric, Integer) -> void
    def parse_second_form(first, final, width, position)
      if first > final
        raise MalformedPDFError, "CidWidths: #{first} must be less than #{final}"
      end

      @ranges << [first, final, width, position]
    end

  end
end
