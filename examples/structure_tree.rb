#!/usr/bin/env ruby

require 'rubygems'
require 'pdf/reader'

if ARGV.empty?
  browser = PDF::Reader.new(StringIO.new(ARGF.read))
else
  browser = PDF::Reader.new(ARGV[0])
end

def process_element(element, depth = 0)
  indent = " " * (depth * 2)
  details = [element.alt_text, element.actual_text].compact.join(" / ")
  page = element.page ? "page: #{element.page.number}" : "page: none"
  puts "#{indent}#{element.type} (#{page}) #{details}".rstrip
  element.children.each do |child|
    process_element(child, depth + 1)
  end
end

browser.structure_tree.each do |element|
  process_element(element)
end
