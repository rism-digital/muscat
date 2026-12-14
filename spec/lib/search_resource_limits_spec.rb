# Run without spec_helper to avoid touching the configured database/Solr core:
# bundle exec rspec --options /dev/null spec/lib/search_resource_limits_spec.rb
require 'active_support/all'
require 'active_record'
require 'action_controller'
require 'sunspot'
$LOAD_PATH.unshift(File.expand_path('../../lib', __dir__))
require 'muscat/adapters/active_record/base'

RSpec.describe Muscat::Adapters::ActiveRecord::Base do
  let(:model) do
    klass = Class.new { extend Muscat::Adapters::ActiveRecord::Base }
    stub_const('BoundedSearchRecord', klass)
    Sunspot.setup(klass) do
      text :title
      integer :id
    end
    klass
  end

  before do
    allow(model).to receive(:solr_search) do |&block|
      @solr_params = Sunspot.new_search(model, &block).query.to_params
      double(results: [], hits: [])
    end
  end

  def reject_search(params, **options)
    expect(model).not_to receive(:solr_search)
    expect { model.search_as_ransack(params, **options) }.to raise_error(ActionController::BadRequest)
  end

  it 'keeps the default pagination and supports the largest UI page size' do
    model.search_as_ransack({})
    expect(@solr_params.slice(:start, :rows)).to eq(start: 0, rows: 30)
    model.search_as_ransack({ page: '101', per_page: '1000' })
    expect(@solr_params.slice(:start, :rows)).to eq(start: 100_000, rows: 1000)
  end

  it 'rejects excessive page sizes and offsets before contacting Solr' do
    reject_search({ per_page: '1001' })
    reject_search({ page: '102', per_page: '1000' })
  end

  it 'rejects zero, negative, fractional, malformed, and oversized pagination values' do
    [0, -1, '0', '-1', '1.5', '30junk', '', [], {}, '9' * 100].each do |value|
      reject_search({ page: value })
      reject_search({ per_page: value })
    end
  end

  it 'does not accept a bulk-mode bypass through request parameters' do
    reject_search({ per_page: '20000', bulk: 'true' })
  end

  it 'allows trusted jobs to keep their batch sizes and paginate beyond the UI limit' do
    model.search_as_ransack({ page: 20, per_page: 20_000 }, bulk: true)
    expect(@solr_params.slice(:start, :rows)).to eq(start: 380_000, rows: 20_000)
    model.search_as_ransack({ page: 201, per_page: 1000 }, bulk: true)
    expect(@solr_params[:start]).to eq(200_000)
    reject_search({ per_page: 20_001 }, bulk: true)
    reject_search({ page: 100_002, per_page: 20_000 }, bulk: true)
  end

  it 'applies the same limits to record navigation before contacting Solr' do
    expect(model).not_to receive(:solr_search)
    expect { model.near_items_as_ransack({ per_page: '1001' }, Object.new) }
      .to raise_error(ActionController::BadRequest)
  end

  it 'also checks internally generated next-page searches against the offset limit' do
    expect(model).not_to receive(:solr_search)
    expect { model.send(:search_with_solr, [], {}, {}, 102, 1000) }
      .to raise_error(ActionController::BadRequest)
  end

  it 'keeps eDisMax syntax intact for Rails request parameters' do
    value = '"Querelle Capricieuse" OR (Silva* AND NOT coro)'
    params = ActionController::Parameters.new(q: { title_cont: value })
    model.search_as_ransack(params)
    expect(@solr_params[:q]).to eq(value)
    expect(@solr_params[:defType]).to eq('edismax')
  end

  it 'allows exactly 50 filters and rejects additional ones' do
    filters = 50.times.to_h { |index| ["search_#{index}", 'Mass'] }
    expect { model.send(:unpack_params, q: filters) }.not_to raise_error
    reject_search({ q: filters.merge('extra' => 'Mass') })
  end

  it 'bounds each value by bytes, including multibyte characters' do
    model.search_as_ransack({ q: { 'title_cont' => 'a' * 4096 } })
    reject_search({ q: { 'title_cont' => 'a' * 4097 } })
    reject_search({ q: { 'title_cont' => 'Ó' * 2049 } })
  end

  it 'bounds the total query size and includes filter keys in that budget' do
    reject_search({ q: 5.times.to_h { |index| ["search_#{index}", 'a' * 4096] } })
    reject_search({ q: { ('x' * 16_384) => 'Mass' } })
  end

  it 'keeps search size limits in force for trusted bulk jobs' do
    reject_search({ q: { 'title_cont' => 'a' * 4097 } }, bulk: true)
  end

  it 'rejects non-text values instead of bypassing the size checks' do
    reject_search({ q: { 'title_cont' => ['Mass'] } })
    reject_search({ q: 'Mass' })
  end
end
