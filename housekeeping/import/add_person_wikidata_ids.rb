# Run with: bin/rails runner housekeeping/import/add_person_wikidata_ids.rb /path/to/links.csv
# CSV columns: Wikidata entity URL, RISM Online person URL (optional header).
require "csv"

path = ARGV.first or abort "Usage: bin/rails runner #{__FILE__} /path/to/links.csv"

CSV.foreach(path, encoding: "bom|utf-8").with_index(1) do |row, line|
  next if row.all? { |value| value.to_s.strip.empty? }

  qid = row[0].to_s.strip[/\Ahttps?:\/\/(?:www\.)?wikidata\.org\/entity\/(Q[1-9][0-9]*)\/?\z/, 1]
  person_id = row[1].to_s.strip[/\Ahttps?:\/\/rism\.online\/people\/([1-9][0-9]*)\/?\z/, 1]
  unless row.size == 2 && qid && person_id
    warn "Line #{line}: skipped header or invalid row"
    next
  end

  person = Person.find_by(id: person_id)
  unless person
    warn "Line #{line}: person #{person_id} not found"
    next
  end

  # WKP is Muscat's Wikidata source code. Recognize legacy URLs too, so
  # rerunning the CSV does not append a second copy of the same identifier.
  existing_ids = person.marc["024"].select do |tag|
    tag["2"].any? { |subfield| %w[WKP WIKIDATA].include?(subfield.content.to_s.strip.upcase) }
  end.flat_map do |tag|
    tag["a"].map { |subfield| subfield.content.to_s.strip.delete_suffix("/").split("/").last }
  end

  if existing_ids.include?(qid)
    puts "SKIP #{person.id}: #{qid} already present"
    next
  elsif existing_ids.any?
    warn "MULTIPLE #{person.id}: already has #{existing_ids.join(', ')}; adding #{qid}"
    next
  end

  # Uses the configured 7# indicators and the normal save/indexing callbacks.
  person.marc.add_tag_with_subfields("024", a: qid, "2": "WKP")
  person.paper_trail_event = "Add wikidata #{qid}"
  person.save!
  puts "ADDED #{person.id}: #{qid}"
end
