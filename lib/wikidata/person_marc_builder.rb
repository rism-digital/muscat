# Map the resolved Wikidata person data to Muscat's existing MARC structure.

require_relative "parsers/base"
require_relative "parsers/date_to_rism"

module Wikidata
  class PersonMarcBuilder
    def initialize(record_in_rism_error:)
      @record_in_rism_error = record_in_rism_error
    end

    def build(data, format, skip_in_rism)
      check_for_existing_rism_person!(data, skip_in_rism)

      profile = ConfigFilePath.get_marc_editor_profile_path("#{Rails.root}/config/marc/#{RISM::MARC}/person/default.marc")
      marc = MarcPerson.new(File.read(profile))
      marc.load_source false
      marc.by_tags("100").each { |tag| tag.destroy_yourself }

      name = if data[:given_name].present? && data[:family_name].present?
        "#{data[:family_name]}, #{data[:given_name]}"
      else
        data[:label]
      end
      marc.add_tag_with_subfields("100", a: name, d: data[:life_dates_100_d])

      if data[:gender]
        marc.by_tags("375").each { |tag| tag.destroy_yourself }
        marc.add_tag_with_subfields("375", a: data[:gender])
      end

      marc.add_tag_with_subfields("024", a: data[:qid], "2": "WKP")
      data[:identifiers].each do |type, ids|
        next if type == "rism"

        ids.each do |identifier|
          if type == "BNF" && !identifier.start_with?("ark:/12148/cb")
            identifier = "ark:/12148/cb#{identifier.delete_prefix("cb")}"
          end
          marc.add_tag_with_subfields("024", a: identifier, "2": type)
        end
      end

      marc.by_tags("400").each { |tag| tag.destroy_yourself } if data[:aliases].any?
      data[:aliases].each do |alternate|
        marc.add_tag_with_subfields("400", a: alternate, j: "xx")
      end

      marc.by_tags("550").each { |tag| tag.destroy_yourself } if data[:occupations].any?
      data[:occupations].each do |occupation|
        marc.add_tag_with_subfields("550", a: occupation[:name]&.capitalize)
      end

      add_place(marc, data[:place_of_birth], "go")
      add_place(marc, data[:place_of_death], "so")

      dates = Parsers::DateToRism.life_date_note(data[:wikidata_dates])
      if dates.present?
        marc.by_tags("678").each { |tag| tag.destroy_yourself }
        marc.add_tag_with_subfields("678", a: dates)
      end
      marc.add_tag_with_subfields("680", a: data[:description]) if data[:description]

      format == :marc ? marc.to_marc.force_encoding("UTF-8") : marc.to_json
    end

    def self.find_muscat_place(wikidata_place)
      if wikidata_place.dig(:getty_tgn)
        place = Place.where(tgn_id: wikidata_place.dig(:getty_tgn))
        return place.first.id if place.first
      end

      place = Place.where(name: wikidata_place[:name])
      return place.first.id if place.first

      "IMPORT-NEW"
    end

    private

    def add_place(marc, place, relationship)
      return unless place&.dig(:name).present?

      marc.add_tag_with_subfields("551", a: place[:name], "i": relationship, "0": self.class.find_muscat_place(place))
    end

    def check_for_existing_rism_person!(data, skip_in_rism)
      return unless data.dig(:identifiers, "rism").present? && skip_in_rism == false

      id = data[:identifiers]["rism"]&.first&.gsub("people/", "")
      person = Person.where(id: id).first
      raise @record_in_rism_error, "#{person.full_name} (#{person.id})" if person
    end
  end
end
