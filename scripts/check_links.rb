#!/usr/bin/env ruby
# frozen_string_literal: true

require "pathname"

ROOT = Pathname(__dir__).parent
MARKDOWN_FILES = Dir.glob(["**/*.md", ".conductor/**/*.md"], base: ROOT).sort

def markdown_links(content)
  content.scan(/\[[^\]]+\]\(([^)]+)\)/).flatten
end

def ignore_link?(link)
  link.start_with?("http://", "https://", "mailto:", "#")
end

errors = []

MARKDOWN_FILES.each do |file_path|
  file = ROOT.join(file_path)
  markdown_links(file.read).each do |link|
    next if ignore_link?(link)

    clean = link.split("#", 2).first
    next if clean.empty?

    target = (file.dirname + clean).cleanpath
    unless target.exist?
      errors << "#{file.relative_path_from(ROOT)} -> missing link target: #{link}"
    end
  end
end

if errors.empty?
  puts("OK: markdown links resolve")
else
  errors.each { |error| warn("ERROR: #{error}") }
  exit(1)
end
