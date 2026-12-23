#!/usr/bin/env ruby

require 'rubygems'
require 'pdf/reader'

if ARGV.empty?
  browser = PDF::Reader.new(StringIO.new(ARGF.read))
else
  browser = PDF::Reader.new(ARGV[0])
end

browser.form_fields.each do |field|
  puts "#{field.name} (#{field.type}, pages #{field.page_numbers.join(', ')}): #{field.value.inspect}"
end
