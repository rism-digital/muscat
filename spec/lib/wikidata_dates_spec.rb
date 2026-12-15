# bundle exec rspec --options /dev/null spec/lib/wikidata_dates_spec.rb
require 'active_support/all'
require_relative '../../lib/wikidata/parsers/base'
require_relative '../../lib/wikidata/parsers/date_to_rism'

RSpec.describe Wikidata::Parsers::DateToRism do
  def statement(time, precision: 9, rank: 'normal')
    { 'rank' => rank, 'value' => { 'type' => 'value', 'content' => {
      'time' => time, 'precision' => precision,
      'calendarmodel' => 'http://www.wikidata.org/entity/Q1985727'
    } } }
  end

  it 'imports both year-only dates from the issue 2041 example, Q90657738' do
    item = { 'statements' => {
      'P569' => [statement('+1826-00-00T00:00:00Z')],
      'P570' => [statement('+1867-00-00T00:00:00Z')]
    } }
    dates = described_class.get_dates(item)

    expect(described_class.wikidata2rism(dates)).to eq('1826-1867')
    expect(described_class.life_date_note(dates)).to eq('1826-1867')
  end

  it 'formats years, months and days without inventing missing components' do
    expect(described_class.format_time_string('+1826-00-00T00:00:00Z', 9)).to eq('1826')
    expect(described_class.format_time_string('+1826-04-00T00:00:00Z', 10)).to eq('04.1826')
    expect(described_class.format_time_string('+1961-08-04T00:00:00Z', 11)).to eq('04.08.1961')
    expect(described_class.format_time_string('+1826-01-01T00:00:00Z', 9)).to eq('1826')
    expect(described_class.format_time_string('+1826-04-01T00:00:00Z', 10)).to eq('04.1826')
  end

  it 'does not mark a known birth year approximate just because its day is unknown' do
    dates = { date_b: '+1826-04-00T00:00:00Z', precision_b: 10 }
    expect(described_class.wikidata2rism(dates)).to eq('1826*')
    expect(described_class.life_date_note(dates)).to eq('04.1826')
  end

  it 'supports death-only dates and string-keyed input' do
    dates = { 'date_d' => '+1867-00-00T00:00:00Z', 'precision_d' => 9, 'type_d' => 'julian' }
    expect(described_class.wikidata2rism(dates)).to eq('1867+ (julian)')
    expect(described_class.life_date_note(dates)).to eq('1867 (julian)')
  end

  it 'keeps calendar information without repeating it' do
    dates = { date_b: '+1826-00-00T00:00:00Z', date_d: '+1867-00-00T00:00:00Z', type_b: :julian, type_d: :julian }
    expect(described_class.wikidata2rism(dates)).to eq('1826-1867 (julian)')
    expect(described_class.life_date_note(dates)).to eq('1826-1867 (julian)')
  end

  it 'falls back to an available date when the preferred statement has no value' do
    unknown = { 'rank' => 'preferred', 'value' => { 'type' => 'somevalue' } }
    item = { 'statements' => { 'P569' => [unknown, statement('+1826-00-00T00:00:00Z')] } }
    expect(described_class.wikidata2rism(described_class.get_dates(item))).to eq('1826*')
  end

  it 'prefers usable preferred dates and ignores deprecated statements' do
    item = { 'statements' => { 'P569' => [
      statement('+1800-00-00T00:00:00Z', rank: 'deprecated'),
      statement('+1826-00-00T00:00:00Z'),
      statement('+1827-00-00T00:00:00Z', rank: 'preferred')
    ] } }
    expect(described_class.wikidata2rism(described_class.get_dates(item))).to eq('1827*')
  end

  it 'omits dates when no usable date exists' do
    expect(described_class.get_dates('statements' => {})).to be_nil
    expect(described_class.wikidata2rism(nil)).to be_nil
    expect(described_class.life_date_note(nil)).to be_nil
    expect(described_class.life_date_note(date_b: 'not a date')).to be_nil
  end
end
