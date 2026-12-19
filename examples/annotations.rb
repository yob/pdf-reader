#!/usr/bin/env ruby

require 'rubygems'
require 'pdf/reader'

if ARGV.empty?
  browser = PDF::Reader.new(StringIO.new(ARGF.read))
else
  browser = PDF::Reader.new(ARGV[0])
end

browser.pages.each do |page|
  page.annotations.each do |annot|
    line = "page #{page.number}: #{annot.subtype} at #{annot.rect.to_a.inspect}"
    line += " contents: #{annot.contents.inspect}" if annot.contents
    line += " uri: #{annot.uri}" if annot.uri
    if annot.destination
      line += " goes to page #{annot.destination.page_number}"
    end
    puts line
  end
end
