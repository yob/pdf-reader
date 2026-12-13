#!/usr/bin/env ruby

require 'rubygems'
require 'pdf/reader'

if ARGV.empty?
  browser = PDF::Reader.new(StringIO.new(ARGF.read))
else
  browser = PDF::Reader.new(ARGV[0])
end

def process_item(item, depth = 0)
  indent = " " * (depth * 2)
  if item.destination
    puts "#{indent}#{item.title} - page: #{item.destination.page_number} type: #{item.destination.type} x: #{item.destination.x} y: #{item.destination.y}"
  else
    puts "#{indent}#{item.title}"
  end
  item.children.each do |child|
    process_item(child, depth + 1)
  end
end

browser.outlines.each do |item|
  process_item(item)
end
