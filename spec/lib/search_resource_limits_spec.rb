# Run without spec_helper to avoid touching the configured database/Solr core:
# bundle exec rspec --options /dev/null spec/lib/search_resource_limits_spec.rb
require 'active_support/all'
require 'active_record'
require 'action_controller'
require 'action_view'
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
      integer :folder_id, multiple: true
      string :status
      string :multiple_order, multiple: true
      boolean :has_note
      time :created_at
      latlon :location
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

  it 'rejects malformed sort parameters and unknown or unsortable fields' do
    [nil, [], {}, 1, 'id', 'id_sideways', 'id_desc junk', 'unknown_desc', 'multiple_desc'].each do |order|
      reject_search({ order: order })
    end
  end

  it 'rejects unknown fulltext and select fields before contacting Solr' do
    reject_search({ q: { 'unknown_cont' => 'Mass' } })
    reject_search({ q: { 'id_with_integer' => 'unknown:1' } })
    reject_search({ q: { 'title!_cont' => 'Mass' } })
  end

  it 'rejects select filters missing a field or value' do
    ['folder_id', ':1', 'folder_id:', 'folder_id: ', 'bad field:1'].each do |value|
      reject_search({ q: { 'id_with_integer' => value } })
    end
  end

  it 'supports string and boolean select filters and preserves colons inside values' do
    model.search_as_ransack({ q: { 'id_with_integer' => 'status:library:section' } })
    expect(@solr_params[:fq].join).to include('status_s:library\\:section')
    model.search_as_ransack({ q: { 'has_note_with_integer' => 'has_note:false' } })
    expect(@solr_params[:fq].join).to include('has_note_b:false')
  end

  it 'rejects invalid dates and incompatible field operations' do
    ['abcd', '2026-02-30', '2026-13-01', 'today'].each do |date|
      reject_search({ q: { 'created_at_gteq' => date } })
    end
    reject_search({ q: { 'id_gteq' => '2026' } })
    reject_search({ q: { 'unknown_lteq' => '2026' } })
    reject_search({ q: { 'id_with_integer' => 'location:1,2' } })
    reject_search({ q: { 'id_with_integer' => 'created_at:not-a-date' } })
  end

  it 'keeps valid year and date range filters working' do
    model.search_as_ransack({ q: { 'created_at_gteq' => '2020', 'created_at_lteq' => '2026-12-14' } })
    expect(@solr_params[:fq].join.delete('\\')).to include('created_at_d:[2020-01-01T00:00:00Z TO 2026-12-14T00:00:00Z]')
  end

  it 'preserves eDisMax expressions and fixes contains aliases and symbol keys' do
    ['"Querelle Capricieuse"', 'Silva* AND NOT coro', 'title_texts:Mass OR (foo~2 AND bar)', 'Querelle\\'].each do |value|
      model.search_as_ransack({ q: { title_contains: value } })
      expect(@solr_params[:q]).to eq(value)
    end
  end

  it 'returns BadRequest for Solr HTTP 400 without exposing its internal response' do
    error = RSolr::Error::Http.new({}, status: 400, body: 'Solr internal syntax details')
    allow(model).to receive(:solr_search).and_raise(error)
    expect { model.search_as_ransack({ q: { 'title_cont' => 'bad syntax' } }) }
      .to raise_error(ActionController::BadRequest, 'Invalid search query')
  end

  it 'does not hide Solr server, connection, or application failures as bad requests' do
    [RSolr::Error::Http.new({}, status: 500, body: 'Server error'), Errno::ECONNREFUSED.new, NoMethodError.new('Application bug')].each do |error|
      allow(model).to receive(:solr_search).and_raise(error)
      expect { model.search_as_ransack({}) }.to raise_error(error.class)
    end
  end

  it 'returns HTTP 400 through Rails exception middleware for malformed requests' do
    app = lambda do |env|
      params = ActionController::Parameters.new(ActionDispatch::Request.new(env).params)
      model.search_as_ransack(params)
      [200, { 'content-type' => 'text/plain' }, ['OK']]
    end
    middleware = ActionDispatch::ShowExceptions.new(app, ActionDispatch::PublicExceptions.new(File.expand_path('../../public', __dir__)))
    request = Rack::MockRequest.new(middleware)

    ['/?q=oops', '/?q[title_cont][]=Mass', '/?order[]=id_desc', '/?q[unknown_cont]=Mass', '/?q[id_with_integer]=folder_id', '/?q[created_at_gteq]=oops'].each do |url|
      expect(request.get(url, 'action_dispatch.show_exceptions' => :all).status).to eq(400)
    end
    expect(request.get('/?q[title_cont]=Mass+OR+Requiem', 'action_dispatch.show_exceptions' => :all).status).to eq(200)

    allow(model).to receive(:solr_search).and_raise(RSolr::Error::Http.new({}, status: 400, body: 'Solr internal syntax details'))
    response = request.get('/?q[title_cont]=invalid', 'action_dispatch.show_exceptions' => :all)
    expect(response.status).to eq(400)
    expect(response.body).not_to include('Solr internal syntax details')
  end
end
