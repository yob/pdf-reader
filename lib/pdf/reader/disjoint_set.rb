# coding: utf-8
# typed: strict
# frozen_string_literal: true

module PDF
  class Reader

    # In computer science, a disjoint-set data structure, also called a union–find data
    # structure or merge–find set, is a data structure that stores a collection of disjoint
    # (non-overlapping) sets.
    #
    #: [Elem < Object]
    class DisjointSet
      include Enumerable

      #: () -> void
      def initialize
        @parents = {} #: Hash[Elem, Elem]
        @ranks = {} #: Hash[Elem, Integer]
      end

      #: (untyped) -> bool
      def contains(item)
        @parents.key?(item)
      end

      # @override(allow_incompatible: true)
      #: () ?{ (Elem) -> untyped } -> untyped
      def each(&block)
        return enum_for(:each) unless block_given?

        @parents.each_key(&block)
      end

      #: () -> Integer
      def length
        @parents.length
      end

      #: (Elem) -> self
      def add(x)
        @parents[x] = x
        @ranks[x] = 0
        self
      end

      #: (Elem) -> Elem
      def find(x)
        parent = @parents.fetch(x)
        return x if parent == x

        find(parent)
      end

      #: () -> Array[Array[Elem]]
      def sets
        cluster_parents = {} #: Hash[Elem, Array[Elem]]
        @parents.each_key do |x|
          (cluster_parents[find(x)] ||= []) << x
        end
        cluster_parents.values
      end

      #: (Elem, Elem) -> self
      def union(x, y)
        x_parent = find(x)
        y_parent = find(y)

        return self if x_parent == y_parent

        x_rank = @ranks.fetch(x_parent)
        y_rank = @ranks.fetch(y_parent)

        if x_rank > y_rank
          @parents[y_parent] = x_parent
        elsif y_rank > x_rank
          @parents[x_parent] = y_parent
        else
          @parents[y_parent] = x_parent
          @ranks[x_parent] = x_rank + 1
        end

        self
      end
    end
  end
end
