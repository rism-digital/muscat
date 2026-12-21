# app/services/wikidata/connector.rb
# Compatibility facade for the Wikidata person import.
#
# Usage:
#   Wikidata::Connector.get_person("Q1387014")

require_relative "client"
require_relative "person_importer"
require_relative "person_marc_builder"

module Wikidata
  class Connector
    class RecordInRISM < StandardError; end

    def self.get_person(qid, format: :marc, skip_in_rism: false, lang: "en", include_all_place_aliases: false)
      data = PersonImporter.new.call(qid, lang: lang, include_all_place_aliases: include_all_place_aliases)
      wikidata2marc(data, format, skip_in_rism)
    end

    def self.wikidata2marc(data, format, skip_in_rism)
      PersonMarcBuilder.new(record_in_rism_error: RecordInRISM).build(data, format, skip_in_rism)
    end

    def self.find_muscat_place(wikidata_place)
      PersonMarcBuilder.find_muscat_place(wikidata_place)
    end

    def self.resolve_external_qid(qid, lang)
      PersonImporter.new.label_for(qid, lang: lang)
    end
  end
end
