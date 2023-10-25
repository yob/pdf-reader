# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'set'

module PDF
  class Reader

    # high level representation of a single PDF page. Ties together the various
    # low level classes in PDF::Reader and provides access to the various
    # components of the page (text, images, fonts, etc) in convenient formats.
    #
    # If you require access to the raw PDF objects for this page, you can access
    # the Page dictionary via the page_object accessor. You will need to use the
    # objects accessor to help walk the page dictionary in any useful way.
    #
    class Page
      extend Forwardable

      # lowlevel hash-like access to all objects in the underlying PDF
      #: PDF::Reader::ObjectHash
      attr_reader :objects

      # the raw PDF object that defines this page
      #: Hash[Symbol, untyped]
      attr_reader :page_object

      # a Hash-like object for storing cached data. Generally this is scoped to
      # the current document and is used to avoid repeating expensive
      # operations
      #: PDF::Reader::ObjectCache | Hash[untyped, untyped]
      attr_reader :cache

      def_delegators :resources, :color_spaces
      def_delegators :resources, :fonts
      def_delegators :resources, :graphic_states
      def_delegators :resources, :patterns
      def_delegators :resources, :procedure_sets
      def_delegators :resources, :properties
      def_delegators :resources, :shadings
      def_delegators :resources, :xobjects

      # creates a new page wrapper.
      #
      # * objects - an ObjectHash instance that wraps a PDF file
      # * pagenum - an int specifying the page number to expose. 1 indexed.
      #
      #: (PDF::Reader::ObjectHash, Integer, ?Hash[Symbol, untyped]) -> void
      def initialize(objects, pagenum, options = {})
        @objects = objects
        @pagenum = pagenum
        @page_ref = objects.page_references[pagenum - 1] #: (Reference | Hash[Symbol, untyped])?
        @page_object = objects.deref_hash(@page_ref) || {} #: Hash[Symbol, untyped]
        @cache       = options[:cache] || {} #: PDF::Reader::ObjectCache | Hash[untyped, untyped]
        @attributes = nil #: Hash[Symbol, untyped] | nil
        @root = nil #: Hash[Symbol, untyped] | nil
        @resources = nil #: PDF::Reader::Resources | nil
        @destinations = options[:destinations] ||
          DestinationResolver.new(objects) #: PDF::Reader::DestinationResolver
        @page_labels = options[:page_labels] ||
          PageLabelResolver.new(objects) #: PDF::Reader::PageLabelResolver

        if @page_object.empty?
          raise InvalidPageError, "Invalid page: #{pagenum}"
        end
      end

      # return the number of this page within the full document
      #
      #: () -> Integer
      def number
        @pagenum
      end

      # The label a viewer shows for this page, like "iv" or "A-3". nil when the PDF doesn't
      # label its pages
      #
      #: () -> String?
      def label
        labels = @page_labels.labels
        labels && labels[@pagenum - 1]
      end

      # return a friendly string representation of this page
      #
      #: () -> String
      def inspect
        "<PDF::Reader::Page page: #{@pagenum}>"
      end

      # Returns the attributes that accompany this page, including
      # attributes inherited from parents.
      #
      #: () -> Hash[Symbol, untyped]
      def attributes
        @attributes ||= {}.tap { |hash|
          page_with_ancestors.reverse.each do |obj|
            hash.merge!(@objects.deref_hash(obj) || {})
          end
        }
        # This shouldn't be necesary, but some non compliant PDFs leave MediaBox
        # out. Assuming 8.5" x 11" is what Acobat does, so we do it too.
        @attributes[:MediaBox] ||= [0,0,612,792]
        @attributes
      end

      #: () -> Numeric
      def height
        rect = Rectangle.new(*attributes[:MediaBox])
        rect.apply_rotation(rotate) if rotate > 0
        rect.height
      end

      #: () -> Numeric
      def width
        rect = Rectangle.new(*attributes[:MediaBox])
        rect.apply_rotation(rotate) if rotate > 0
        rect.width
      end

      #: () -> Array[Numeric]
      def origin
        rect = Rectangle.new(*attributes[:MediaBox])
        rect.apply_rotation(rotate) if rotate > 0

        rect.bottom_left
      end

      # Convenience method to identify the page's orientation.
      #
      #: () -> String
      def orientation
        if height > width
          "portrait"
        else
          "landscape"
        end
      end

      # returns the plain text content of this page encoded as UTF-8. Any
      # characters that can't be translated will be returned as a ▯
      #
      # Superscripts and subscripts use their Unicode forms when Unicode has a form for every
      # character in them, like the ₂ in H₂O. Pass unicode_scripts: false to keep the
      # characters they're drawn with.
      #
      #: (?Hash[Symbol, untyped]) -> String
      def text(opts = {})
        receiver = PageTextReceiver.new
        walk(receiver)
        runs = receiver.runs(opts)

        # rectangles[:MediaBox] can never be nil, but I have no easy way to tell sorbet that atm
        mediabox = rectangles[:MediaBox] || Rectangle.new(0, 0, 0, 0)

        PageLayout.new(runs, mediabox, unicode_scripts: opts.fetch(:unicode_scripts, true)).to_s
      end
      alias :to_s :text

      #: (?Hash[Symbol, untyped]) -> Array[PDF::Reader::TextRun]
      def runs(opts = {})
        receiver = PageTextReceiver.new
        walk(receiver)
        receiver.runs(opts)
      end

      # processes the raw content stream for this page in sequential order and
      # passes callbacks to the receiver objects.
      #
      # This is mostly low level and you can probably ignore it unless you need
      # access to something like the raw encoded text. For an example of how
      # this can be used as a basis for higher level functionality, see the
      # text() method
      #
      # If someone was motivated enough, this method is intended to provide all
      # the data required to faithfully render the entire page. If you find
      # some required data isn't available it's a bug - let me know.
      #
      # Many operators that generate callbacks will reference resources stored
      # in the page header - think images, fonts, etc. To facilitate these
      # operators, the first available callback is page=. If your receiver
      # accepts that callback it will be passed the current
      # PDF::Reader::Page object. Use the Page#resources method to grab any
      # required resources.
      #
      # It may help to think of each page as a self contained program made up of
      # a set of instructions and associated resources. Calling walk() executes
      # the program in the correct order and calls out to your implementation.
      #
      #: (*untyped) -> untyped
      def walk(*receivers)
        receivers = receivers.map { |receiver|
          ValidatingReceiver.new(receiver)
        }
        callback(receivers, :page=, [self])
        content_stream(receivers, raw_content)
      end

      # returns the raw content stream for this page. This is plumbing, nothing to
      # see here unless you're a PDF nerd like me.
      #
      #: () -> String
      def raw_content
        contents = objects.deref_stream_or_array(@page_object[:Contents])
        [contents].flatten.compact.map { |obj|
          objects.deref_stream(obj)
        }.compact.map { |obj|
          obj.unfiltered_data
        }.join(" ")
      end

      # returns the angle to rotate the page clockwise. Always 0, 90, 180 or 270
      #
      #: () -> Integer
      def rotate
        value = attributes[:Rotate].to_i
        case value
        when 0, 90, 180, 270
          value
        else
          0
        end
      end

      # returns the "boxes" that define the page object.
      # values are defaulted according to section 7.7.3.3 of the PDF Spec 1.7
      #
      # DEPRECATED. Recommend using Page#rectangles instead
      #
      #: () -> Hash[Symbol, Array[Numeric]]
      def boxes
        # In ruby 2.4+ we could use Hash#transform_values
        Hash[rectangles.map{ |k,rect| [k,rect.to_a] } ]
      end

      # returns the "boxes" that define the page object.
      # values are defaulted according to section 7.7.3.3 of the PDF Spec 1.7
      #
      #: () -> Hash[Symbol, PDF::Reader::Rectangle]
      def rectangles
        # attributes[:MediaBox] can never be nil, but I have no easy way to tell sorbet that atm
        mediabox = objects.deref_array_of_numbers(attributes[:MediaBox]) || []
        cropbox = objects.deref_array_of_numbers(attributes[:CropBox]) || mediabox
        bleedbox = objects.deref_array_of_numbers(attributes[:BleedBox]) || cropbox
        trimbox = objects.deref_array_of_numbers(attributes[:TrimBox]) || cropbox
        artbox = objects.deref_array_of_numbers(attributes[:ArtBox]) || cropbox

        begin
          mediarect = Rectangle.from_array(mediabox)
          croprect = Rectangle.from_array(cropbox)
          bleedrect = Rectangle.from_array(bleedbox)
          trimrect = Rectangle.from_array(trimbox)
          artrect = Rectangle.from_array(artbox)
        rescue ArgumentError => e
          raise MalformedPDFError, e.message
        end

        if rotate > 0
          mediarect.apply_rotation(rotate)
          croprect.apply_rotation(rotate)
          bleedrect.apply_rotation(rotate)
          trimrect.apply_rotation(rotate)
          artrect.apply_rotation(rotate)
        end

        {
          MediaBox: mediarect,
          CropBox: croprect,
          BleedBox: bleedrect,
          TrimBox: trimrect,
          ArtBox: artrect,
        }
      end

      # returns the annotations on this page, like links, comments and form fields, as an
      # Array of PDF::Reader::Annotation objects in the order the page lists them. Skips
      # annotations without a type or a valid rectangle
      #
      #: () -> Array[PDF::Reader::Annotation]
      def annotations
        result = [] #: Array[PDF::Reader::Annotation]
        (@objects.deref_array(@page_object[:Annots]) || []).each do |ref|
          annot = @objects.deref(ref)
          next unless annot.is_a?(::Hash)

          subtype = @objects.deref(annot[:Subtype])
          rect = annotation_rect(annot[:Rect])
          next unless subtype.is_a?(Symbol) && rect

          contents = @objects.deref(annot[:Contents])
          contents = contents.is_a?(String) ? EncodingUtils.string_to_utf8(contents) : nil
          result << Annotation.new(
            subtype, rect, contents, annotation_uri(annot), @destinations.destination_for(annot)
          )
        end
        result
      end

      # returns all text on the page as an array of Paragraphs.
      def paragraphs(opts = {})
        minimum_horizontal_overlap_percentage = opts.fetch(:minimum_horizontal_overlap_percentage, 0.80)
        maximum_multiplied_leading            = opts.fetch(:maximum_multiplied_leading, 1.40)
        # maximum_allowed_font_difference       = opts.fetch(:maximum_allowed_font_difference, 1.00)

        receiver = PageTextReceiver.new
        walk(receiver)
        runs = receiver.runs(opts)

        disjoint_set = DisjointSet.new
        runs.each { |run| disjoint_set.add(run) }

        disjoint_set.each do |l0|
          disjoint_set.each do |l1|
            next if l0 == l1
            next if disjoint_set.find(l0) == disjoint_set.find(l1)

            overlap_percentage = l0.horizontal_overlap(l1)
            leading = (l0.y - l1.y).abs / [l0.font_size, l1.font_size].min

            if overlap_percentage >= minimum_horizontal_overlap_percentage && leading <= maximum_multiplied_leading
              disjoint_set.union(l0, l1) && next
            end
          end
        end

        paragraphs = disjoint_set.sets.map do |set|
          # remember, pdf page origin is bottom left corner
          leftmost_x = set.map(&:x).min
          topmost_y = set.map(&:y).max
          text = set.map(&:text).join(' ')

          Paragraph.new(text, PDF::Reader::Point.new(leftmost_x, topmost_y))
        end

        paragraphs.map(&:text)
      end

      private

      # An annotation's rectangle, rotated to match the coordinates of text runs on this page.
      # nil unless value is an array of four numbers
      #
      #: (untyped) -> PDF::Reader::Rectangle?
      def annotation_rect(value)
        values = @objects.deref(value)
        return unless values.is_a?(::Array) && values.size == 4

        values = values.map { |obj| @objects.deref(obj) }
        return unless values.all? { |num| num.is_a?(Numeric) }

        x1, y1, x2, y2 = values.map(&:to_f)
        case rotate
        when 90 then Rectangle.new(y1, -x1, y2, -x2)
        when 180 then Rectangle.new(-x1, -y1, -x2, -y2)
        when 270 then Rectangle.new(-y1, x1, -y2, x2)
        else Rectangle.new(x1, y1, x2, y2)
        end
      end

      # The URL a URI action opens (PDF 32000-1:2008 section 12.6.4.7)
      #
      #: (Hash[Symbol, untyped]) -> String?
      def annotation_uri(annot)
        action = @objects.deref(annot[:A])
        return unless action.is_a?(::Hash) && action[:S] == :URI

        uri = @objects.deref(action[:URI])
        EncodingUtils.string_to_utf8(uri) if uri.is_a?(String)
      end

      #: () -> Hash[Symbol, untyped]
      def root
        @root ||= objects.deref_hash(@objects.trailer[:Root]) || {}
      end

      # Returns the resources that accompany this page. Includes
      # resources inherited from parents.
      #
      #: () -> PDF::Reader::Resources
      def resources
        @resources ||= Resources.new(@objects, @objects.deref_hash(attributes[:Resources]) || {})
      end

      #: (Array[untyped], String) -> void
      def content_stream(receivers, instructions)
        buffer       = Buffer.new(StringIO.new(instructions), :content_stream => true)
        parser       = Parser.new(buffer, operators: PagesStrategy::OPERATORS, objects: @objects)
        params       = []

        while (token = parser.parse_token)
          if token.kind_of?(Token) && method_name = PagesStrategy::OPERATORS[token]
            callback(receivers, method_name, params)
            params.clear
          else
            params << token
          end
        end
      rescue EOFError
        raise MalformedPDFError, "End Of File while processing a content stream"
      end

      # calls the name callback method on each receiver object with params as the arguments
      #
      # The silly style here is because sorbet won't let me use splat arguments
      #
      #: (Array[Object], Symbol, ?Array[untyped]) -> void
      def callback(receivers, name, params=[])
        receivers.each do |receiver|
          if receiver.respond_to?(name)
            case params.size
            when 0 then receiver.send(name)
            when 1 then receiver.send(name, params[0])
            when 2 then receiver.send(name, params[0], params[1])
            when 3 then receiver.send(name, params[0], params[1], params[2])
            when 4 then receiver.send(name, params[0], params[1], params[2], params[3])
            when 5 then receiver.send(name, params[0], params[1], params[2], params[3], params[4])
            when 6
              receiver.send(
                name, params[0], params[1], params[2], params[3], params[4], params[5]
              )
            when 7
              receiver.send(
                name, params[0], params[1], params[2], params[3], params[4], params[5],
                params[6]
              )
            when 8
              receiver.send(
                name, params[0], params[1], params[2], params[3], params[4], params[5],
                params[6], params[7]
              )
            when 9
              receiver.send(
                name, params[0], params[1], params[2], params[3], params[4], params[5],
                params[6], params[7], params[8]
              )
            else
              receiver.send(
                name, params[0], params[1], params[2], params[3], params[4], params[5],
                params[6], params[7], params[8], params[9]
              )
            end
          end
        end
      end

      #: () -> untyped
      def page_with_ancestors
        [ @page_object ] + ancestors(@page_object[:Parent], Set[@page_ref.hash])
      end

      #: (?untyped, ?Set[Integer]) -> untyped
      def ancestors(origin = @page_object[:Parent], seen = Set.new)
        if origin.nil?
          []
        elsif seen.include?(origin.hash)
          raise PDF::Reader::MalformedPDFError.new("loop found in ancestor path")
        else
          obj = objects.deref_hash(origin)
          if obj.nil?
            raise MalformedPDFError, "parent must not be nil"
          end
          [ select_inheritable(obj) ] + ancestors(obj[:Parent], seen.add(origin.hash))
        end
      end

      # select the elements from a Pages dictionary that can be inherited by
      # child Page dictionaries.
      #
      #: (Hash[Symbol, untyped]) -> Hash[Symbol, untyped]
      def select_inheritable(obj)
        ::Hash[obj.select { |key, value|
          [:Resources, :MediaBox, :CropBox, :Rotate, :Parent].include?(key)
        }]
      end

    end
  end
end

Paragraph = Struct.new('Paragraph', :text, :origin)

# In computer science, a disjoint-set data structure, also called a union–find data structure or merge–find set,
# is a data structure that stores a collection of disjoint (non-overlapping) sets.
class DisjointSet
  include Enumerable

  def initialize
    @parents = {}
    @ranks = {}
  end

  def contains(item)
    @parents.key?(item)
  end

  def each(&block)
    if block_given?
      @parents.each_key(&block)
    else
      to_enum(:each)
    end
  end

  def length
    @parents.length
  end

  def add(x)
    @parents[x] = x
    @ranks[x] = 0
    self
  end

  def find(x)
    return x if @parents[x] == x

    find(@parents[x])
  end

  def pop(x)
    raise NotImplementedError, "Remove operation not supported"
  end

  def sets
    cluster_parents = {}
    @parents.each_key do |x|
      p = find(x)
      cluster_parents[p] = [] unless cluster_parents.key?(p)
      cluster_parents[p].push(x)
    end
    cluster_parents.values
  end

  def union(x, y)
    x_parent = find(x)
    y_parent = find(y)

    return self if x_parent == y_parent

    if @ranks[x_parent] > @ranks[y_parent]
      @parents[y_parent] = x_parent
    elsif @ranks[y_parent] > @ranks[x_parent]
      @parents[x_parent] = y_parent
    else
      @parents[y_parent] = x_parent
      @ranks[x_parent] += 1
    end

    self
  end
end
