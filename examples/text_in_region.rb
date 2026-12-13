#!/usr/bin/env ruby
# coding: utf-8

# Extract the text from part of a page, like one column of a two column layout.
#
# Page#text lays the whole page out as it looks, so the lines of side by side
# columns are interleaved. Passing a rectangle with the rect: option extracts only
# the text inside it, so each column can be read on its own.
#
# PDF coordinates are in points (1/72 inch), measured from the bottom left of the
# page. To find the coordinates for a region, print the position of each run of
# text:
#
#   page.runs.each { |run| puts "#{run.x.round} #{run.y.round} #{run.text}" }

require 'rubygems'
require 'pdf/reader'

filename = File.expand_path(File.dirname(__FILE__)) + "/../spec/data/column_integration.pdf"

PDF::Reader.open(filename) do |reader|
  page = reader.page(1)

  # This page has a full width headline and paragraph at the top, then two
  # columns below y=570 that meet in the middle of the page at x=306.
  # Rectangle.new takes the bottom left x and y, then the top right x and y.
  left_column  = PDF::Reader::Rectangle.new(0,   0, 306, 570)
  right_column = PDF::Reader::Rectangle.new(306, 0, 612, 570)

  puts page.text(rect: left_column)
  puts
  puts "------"
  puts
  puts page.text(rect: right_column)
end
