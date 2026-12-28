# Add 856 $x/$z/$u subfields to existing Source records from a CSV/TSV file.
#
# Usage:
#   bin/rails runner housekeeping/correct/161_add_856_from_csv.rb input.csv
#
# Required headers:
#   id (or source_id / muscat_id) and x, z, u
#
# The 856 headers may also be written as 856$x, 856$z, and 856$u.
# Comma-, semicolon-, and tab-separated files are accepted. Empty $x/$z values
# are omitted; a non-blank $u is required. Every row is processed, including
# repeated Source IDs.
# A non-blank 856 $u is unique per Source: rows with an existing $u are
# reported as UNCHANGED, regardless of their $x or $z values.

require "csv"

USAGE = <<~HELP
  Usage:
    bin/rails runner housekeeping/correct/161_add_856_from_csv.rb FILE

  Required CSV columns:
    id,x,z,u

  The ID column may also be named source_id or muscat_id. The MARC columns
  may be named 856$x, 856$z, and 856$u. Comma, semicolon, and tab separators
  are supported. Output is a TSV report on stdout.
HELP

def normalized_header(header)
  header.to_s.strip.downcase.gsub(/[^a-z0-9]/, "")
end

def column_separator(filename)
  first_line = File.open(filename, "r:bom|utf-8", &:gets).to_s
  ["\t", ",", ";"].max_by { |separator| first_line.count(separator) }
end

def output_tsv(*values)
  puts CSV.generate_line(values, col_sep: "\t")
end

filename = ARGV.shift
if filename.nil? || ARGV.any? || !File.file?(filename)
  warn USAGE
  exit 1
end

separator = column_separator(filename)
headers = CSV.open(filename, "r:bom|utf-8", headers: true, col_sep: separator) do |table|
  table.first&.headers
end

if headers.nil?
  warn "The input file is empty."
  exit 1
end

normalized_headers = headers.to_h { |header| [normalized_header(header), header] }
id_candidates = %w[id sourceid muscatid rismquellid].filter_map do |candidate|
  normalized_headers[candidate]
end.uniq

if id_candidates.length != 1
  warn "Expected exactly one ID column named id, source_id, muscat_id, or rism_quell_id."
  exit 1
end

field_columns = %w[x z u].to_h do |subfield|
  candidates = [subfield, "856#{subfield}"].filter_map do |candidate|
    normalized_headers[candidate]
  end.uniq

  if candidates.length != 1
    warn "Expected exactly one column for 856 $#{subfield} (#{subfield} or 856$#{subfield})."
    exit 1
  end

  [subfield, candidates.first]
end

counts = Hash.new(0)
output_tsv("source_id", "status", "details")

CSV.foreach(filename, headers: true, col_sep: separator, encoding: "bom|utf-8") do |row|
  source_id = row[id_candidates.first].to_s.strip

  if source_id.empty?
    counts["INVALID ROW"] += 1
    output_tsv("", "INVALID ROW", "source ID is blank")
    next
  end

  subfields = field_columns.each_with_object({}) do |(subfield, column), values|
    content = row[column].to_s.strip
    values[subfield] = content unless content.empty?
  end

  unless subfields["u"]
    counts["INVALID ROW"] += 1
    output_tsv(source_id, "INVALID ROW", "856 $u is required")
    next
  end

  source = Source.find_by(id: source_id)
  unless source
    counts["SOURCE NOT FOUND"] += 1
    output_tsv(source_id, "SOURCE NOT FOUND", nil)
    next
  end

  begin
    marc = source.marc
    marc.load_source

    url = subfields["u"]
    already_present = if url
      (marc["856"] || []).any? do |field|
        Array(field["u"]).any? { |node| node.content.to_s.strip == url }
      end
    else
      false
    end

    if already_present
      counts["UNCHANGED"] += 1
      output_tsv(source_id, "UNCHANGED", "856 $u already exists")
      next
    end

    marc.add_tag_with_subfields("856", subfields.transform_keys(&:to_sym))
    source.paper_trail_event = "Add 856 $x/$z/$u from CSV"
    source.save!

    counts["ADDED"] += 1
    output_tsv(source_id, "ADDED", nil)
  rescue StandardError => error
    counts["ERROR"] += 1
    output_tsv(source_id, "ERROR", error.message)
  end
end

warn counts.sort.map { |status, count| "#{status}: #{count}" }.join(", ")
