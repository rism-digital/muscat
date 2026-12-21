# Fetch and resolve the Wikidata items needed for a Muscat person record.

require_relative "client"
require_relative "parsers/base"
require_relative "parsers/person_core"
require_relative "parsers/date_to_rism"
require_relative "parsers/identifiers"
require_relative "parsers/place_qid"

module Wikidata
  class PersonImporter
    def initialize(client_factory: -> { Client.new })
      @client_factory = client_factory
    end

    def call(qid, lang: "en", include_all_place_aliases: false)
      # Kept for compatibility with Connector#get_person. The current import has
      # never included all place aliases in its output.

      client = @client_factory.call
      person_item = client.get_item(qid)

      core = Parsers::PersonCore.extract(person_item, lang: lang)
      identifiers = Parsers::Identifiers.extract(person_item)
      data = core.merge(identifiers: identifiers)

      dates = Parsers::DateToRism.get_dates(person_item)
      data[:wikidata_dates] = dates
      data[:life_dates_100_d] = Parsers::DateToRism.wikidata2rism(dates)

      data[:occupations] = resolve_qid_labels(data[:occupation_qids], client: client, lang: lang)
      data[:place_of_birth] = resolve_place_hash(data[:place_of_birth_qid], lang: lang) if data[:place_of_birth_qid]
      data[:place_of_death] = resolve_place_hash(data[:place_of_death_qid], lang: lang) if data[:place_of_death_qid]
      data[:residences] = Array(data[:residences_qids]).map { |place_qid| resolve_place_hash(place_qid, lang: lang) }
      data[:work_locations] = Array(data[:work_locations_qids]).map { |place_qid| resolve_place_hash(place_qid, lang: lang) }
      data[:family_name] = label_for(data[:family_name_qid], lang: lang) if data[:family_name_qid]
      data[:given_name] = label_for(data[:given_name_qid], lang: lang) if data[:given_name_qid]

      data
    end

    def label_for(qid, lang:)
      item_json = @client_factory.call.get_item(qid)
      Parsers::Base.label(item_json, lang: lang)
    end

    private

    def resolve_place_hash(place_qid, lang:)
      client = @client_factory.call
      place_item = client.get_item(place_qid)
      place = Parsers::PlaceQid.extract_place(place_item, lang: lang)

      if (country_qid = place.delete(:country_qid))
        country_item = client.get_item(country_qid)
        place[:country] = {
          qid: country_qid,
          name: Parsers::Base.label(country_item, lang: lang)
        }
      end

      place
    rescue => error
      # A failed related place lookup does not fail the whole person import.
      { qid: place_qid, error: error.message }
    end

    def resolve_qid_labels(qids, client:, lang:)
      Array(qids).map do |qid|
        item = client.get_item(qid)
        { qid: qid, name: Parsers::Base.label(item, lang: lang) || qid }
      rescue => error
        { qid: qid, error: error.message }
      end
    end
  end
end
