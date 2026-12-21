require 'rails_helper'

RSpec.describe Wikidata::PersonImporter do
  def item_statement(value)
    { 'rank' => 'normal', 'value' => { 'type' => 'value', 'content' => value } }
  end

  def item(id, label, statements = {})
    { 'id' => id, 'labels' => { 'en' => label }, 'statements' => statements }
  end

  it 'keeps the existing related-item resolution shape and request order' do
    items = {
      'Q1' => item('Q1', 'Person', {
        'P106' => [item_statement('Q8')],
        'P19' => [item_statement('Q2')],
        'P20' => [item_statement('Q3')],
        'P551' => [item_statement('Q4')],
        'P937' => [item_statement('Q5')],
        'P734' => [item_statement('Q6')],
        'P735' => [item_statement('Q7')]
      }),
      'Q2' => item('Q2', 'Birthplace', {
        'P17' => [item_statement('Q9')],
        'P1667' => [item_statement('12345')]
      }),
      'Q3' => item('Q3', 'Deathplace'),
      'Q4' => item('Q4', 'Residence'),
      'Q5' => item('Q5', 'Workplace'),
      'Q6' => item('Q6', 'Family name'),
      'Q7' => item('Q7', 'Given name'),
      'Q8' => item('Q8', 'composer'),
      'Q9' => item('Q9', 'Country')
    }
    calls = []
    factory_calls = 0
    client_factory = lambda do
      factory_calls += 1
      client_number = factory_calls
      Object.new.tap do |client|
        client.define_singleton_method(:get_item) do |qid|
          calls << [client_number, qid]
          items.fetch(qid)
        end
      end
    end

    data = described_class.new(client_factory: client_factory).call('Q1', include_all_place_aliases: true)

    expect(calls).to eq([
      [1, 'Q1'], [1, 'Q8'], [2, 'Q2'], [2, 'Q9'], [3, 'Q3'],
      [4, 'Q4'], [5, 'Q5'], [6, 'Q6'], [7, 'Q7']
    ])
    expect(factory_calls).to eq(7)
    expect(data[:gender]).to eq('unknown')
    expect(data[:occupations]).to eq([{ qid: 'Q8', name: 'composer' }])
    expect(data[:place_of_birth]).to eq({
      qid: 'Q2', name: 'Birthplace', getty_tgn: ['12345'],
      country: { qid: 'Q9', name: 'Country' }
    })
    expect(data[:place_of_death]).to eq({ qid: 'Q3', name: 'Deathplace', getty_tgn: [] })
    expect(data[:residences]).to eq([{ qid: 'Q4', name: 'Residence', getty_tgn: [] }])
    expect(data[:work_locations]).to eq([{ qid: 'Q5', name: 'Workplace', getty_tgn: [] }])
    expect(data[:family_name]).to eq('Family name')
    expect(data[:given_name]).to eq('Given name')
    expect(data).not_to have_key(:aliases_all)
  end

  it 'keeps related-item failures localized to their current result fields' do
    person_item = item('Q1', 'Person', {
      'P106' => [item_statement('Q8')],
      'P19' => [item_statement('Q2')]
    })
    client_factory = lambda do
      Object.new.tap do |client|
        client.define_singleton_method(:get_item) do |qid|
          raise 'occupation unavailable' if qid == 'Q8'
          raise 'place unavailable' if qid == 'Q2'
          person_item
        end
      end
    end

    data = described_class.new(client_factory: client_factory).call('Q1')

    expect(data[:occupations]).to eq([{ qid: 'Q8', error: 'occupation unavailable' }])
    expect(data[:place_of_birth]).to eq({ qid: 'Q2', error: 'place unavailable' })
  end
end
