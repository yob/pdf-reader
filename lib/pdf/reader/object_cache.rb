# coding: utf-8
# typed: strict
# frozen_string_literal: true

require 'hashery/lru_hash'

class PDF::Reader

  # A Hash-like object for caching commonly used objects from a PDF file.
  #
  # This is an internal class, no promises about a stable API.
  #
  class ObjectCache # nodoc

    # These object types use little memory and are accessed a heap of times as
    # part of random page access, so we'll cache the unmarshalled objects and
    # avoid lots of repetitive (and expensive) tokenising
    CACHEABLE_TYPES = [:Catalog, :Page, :Pages] #: Array[Symbol]

    #: Integer
    attr_reader :hits

    #: Integer
    attr_reader :misses

    #: (?untyped) -> void
    def initialize(lru_size = 1000)
      @objects = {} #: Hash[untyped, untyped]
      @lru_cache = Hashery::LRUHash.new(lru_size.to_i) #: Hashery::LRUHash
      @hits = 0 #: Integer
      @misses = 0 #: Integer
    end

    #: (untyped) -> untyped
    def [](key)
      update_stats(key)
      @objects[key] || @lru_cache[key]
    end

    #: (untyped, untyped) -> untyped
    def []=(key, value)
      if cacheable?(value)
        @objects[key] = value
      else
        @lru_cache[key] = value
      end
    end

    #: (untyped, ?untyped) -> untyped
    def fetch(key, local_default = nil)
      update_stats(key)
      @objects[key] || @lru_cache.fetch(key) { local_default }
    end

    #: () { ([untyped, untyped]) -> untyped } -> untyped
    def each(&block)
      @objects.each(&block)
      @lru_cache.each(&block)
    end
    alias :each_pair :each

    #: () { (untyped) -> untyped } -> untyped
    def each_key(&block)
      @objects.each_key(&block)
      @lru_cache.each_key(&block)
    end

    #: () { (untyped) -> untyped } -> untyped
    def each_value(&block)
      @objects.each_value(&block)
      @lru_cache.each_value(&block)
    end

    #: () -> Integer
    def size
      @objects.size + @lru_cache.size
    end
    alias :length :size

    #: () -> bool
    def empty?
      @objects.empty? && @lru_cache.empty?
    end

    #: (untyped) -> bool
    def include?(key)
      @objects.include?(key) || @lru_cache.include?(key)
    end
    alias :has_key? :include?
    alias :key? :include?
    alias :member? :include?

    #: (untyped) -> bool
    def has_value?(value)
      @objects.has_value?(value) || @lru_cache.has_value?(value)
    end

    #: () -> String
    def to_s
      "<PDF::Reader::ObjectCache size: #{self.size}>"
    end

    #: () -> Array[untyped]
    def keys
      @objects.keys + @lru_cache.keys
    end

    #: () -> Array[untyped]
    def values
      @objects.values + @lru_cache.values
    end

    private

    #: (untyped) -> void
    def update_stats(key)
      if has_key?(key)
        @hits += 1
      else
        @misses += 1
      end
    end

    #: (untyped) -> bool?
    def cacheable?(obj)
      obj.is_a?(Hash) && CACHEABLE_TYPES.include?(obj[:Type])
    end

  end
end
