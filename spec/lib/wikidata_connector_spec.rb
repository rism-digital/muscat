require 'rails_helper'

RSpec.describe Wikidata::Connector do
  def string_statement(value)
    { 'rank' => 'normal', 'value' => { 'type' => 'value', 'content' => value } }
  end

  def time_statement(time)
    { 'rank' => 'normal', 'value' => { 'type' => 'value', 'content' => {
      'time' => time, 'precision' => 9,
      'calendarmodel' => 'http://www.wikidata.org/entity/Q1985727'
    } } }
  end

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

  it 'keeps the public import flow and builds the same person fields' do
    person_item = {
      'id' => 'Q1',
      'labels' => { 'en' => 'Test Person' },
      'descriptions' => { 'en' => 'A composer' },
      'aliases' => { 'en' => [{ 'value' => 'Alternate Name' }] },
      'statements' => {
        'P21' => [string_statement('Q6581097')],
        'P106' => [string_statement('Q49757')],
        'P227' => [string_statement('123456')],
        'P569' => [time_statement('+1826-00-00T00:00:00Z')],
        'P570' => [time_statement('+1867-00-00T00:00:00Z')]
      }
    }
    occupation_item = { 'labels' => { 'en' => 'composer' } }
    client = instance_double(Wikidata::Client)
    allow(Wikidata::Client).to receive(:new).and_return(client)
    expect(client).to receive(:get_item).with('Q1').twice.and_return(person_item)
    expect(client).to receive(:get_item).with('Q49757').twice.and_return(occupation_item)

    result = described_class.get_person('Q1', format: :marc, skip_in_rism: true)
    marc = MarcPerson.new(result)
    marc.load_source(false)

    expect(marc.first_occurance('100', 'a').content).to eq('Test Person')
    expect(marc.first_occurance('100', 'd').content).to eq('1826-1867')
    expect(marc.first_occurance('375', 'a').content).to eq('male')
    expect(marc.first_occurance('024', 'a').content).to eq('Q1')
    expect(marc.first_occurance('400', 'a').content).to eq('Alternate Name')
    expect(marc.first_occurance('550', 'a').content).to eq('Composer')
    expect(marc.first_occurance('678', 'a').content).to eq('1826-1867')
    expect(marc.first_occurance('680', 'a').content).to eq('A composer')

    json_result = described_class.get_person('Q1', format: :json, skip_in_rism: true)
    expect(json_result).to be_a(Hash)
    expect(json_result.to_json).to include('Test Person')
  end

  it 'retains the existing RISM duplicate exception' do
    existing = instance_double(Person, full_name: 'Existing Person', id: 42)
    allow(Person).to receive(:where).with(id: '42').and_return([existing])
    data = { identifiers: { 'rism' => ['people/42'] } }

    expect { described_class.wikidata2marc(data, :marc, false) }
      .to raise_error(described_class::RecordInRISM, 'Existing Person (42)')
  end

  it 'matches places by TGN first, then by exact name, and keeps relationship codes' do
    birth_place = instance_double(Place, id: 101)
    death_place = instance_double(Place, id: 202)
    allow(Place).to receive(:where).with(tgn_id: ['TGN-101']).and_return([birth_place])
    allow(Place).to receive(:where).with(tgn_id: []).and_return([])
    allow(Place).to receive(:where).with(name: 'Deathplace').and_return([death_place])
    data = {
      qid: 'Q1', label: 'Test Person', identifiers: {}, aliases: [], occupations: [],
      place_of_birth: { name: 'Birthplace', getty_tgn: ['TGN-101'] },
      place_of_death: { name: 'Deathplace', getty_tgn: [] }
    }

    result = described_class.wikidata2marc(data, :marc, true)
    marc = MarcPerson.new(result)
    marc.load_source(false)
    places = marc.by_tags('551')

    expect(places.map { |field| field['a'].first.content }).to eq(['Birthplace', 'Deathplace'])
    expect(places.map { |field| field['i'].first.content }).to eq(['go', 'so'])
    expect(places.map { |field| field['0'].first.content }).to eq(['101', '202'])
  end

end
