require 'rails_helper'

RSpec.describe Wikidata::Connector do
  it 'includes year-only dates in both 100$d and 678$a' do
    dates = { date_b: '+1826-00-00T00:00:00Z', precision_b: 9, date_d: '+1867-00-00T00:00:00Z', precision_d: 9 }
    data = {
      qid: 'Q90657738', label: 'Chiletti, Antonio Maria', gender: 'male',
      aliases: [], occupations: [], identifiers: {}, wikidata_dates: dates,
      life_dates_100_d: Wikidata::Parsers::DateToRism.wikidata2rism(dates)
    }
    result = described_class.wikidata2marc(data, :marc, true)
    marc = MarcPerson.new(result)
    marc.load_source(false)

    expect(marc.first_occurance('100', 'd').content).to eq('1826-1867')
    expect(marc.by_tags('678').size).to eq(1)
    expect(marc.first_occurance('678', 'a').content).to eq('1826-1867')
    expect(marc.by_tags('375').size).to eq(1)
  end
end
