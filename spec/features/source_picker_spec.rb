require 'rails_helper'

RSpec.describe 'Source selection window', type: :feature, js: true do
  before do
    login_as create(:admin, workgroups: []), scope: :user
    visit new_admin_source_path(new_record_type: 'source')
  end

  def capture_picker_url(value: nil, siglum: 'D-F', controller: 'sources')
    page.execute_script(<<~JS, value, siglum, controller)
      window.open = function(url) { window.capturedPickerUrl = url; return {closed: false}; };
      var button = $('.new_window_select[title="Search Composite"]').first();
      button.data('controller', arguments[2]);
      button.data('selection-lib-siglum', arguments[1]);
      if (arguments[0] !== null) {
        button.data('new-window-field', 'title_cont');
        button.closest('.tag_container').find('.autocomplete_new_window').val(arguments[0]);
      }
      button.trigger('mousedown').trigger('click');
      clearInterval(_interval);
      $('#wrapper').unblock();
      _child = null;
      _nw_destination = null;
    JS
    URI.parse(page.evaluate_script('window.capturedPickerUrl'))
  end

  it 'opens newest-first and preserves the selected record type and library' do
    url = capture_picker_url
    query = URI.decode_www_form(url.query).to_h

    expect(url.path).to eq('/admin/sources')
    expect(query).to include(
      'select' => 'true', 'page' => '1', 'order' => 'id_desc',
      'q[record_type_with_integer]' => "record_type:#{MarcSource::RECORD_TYPES[:composite_volume]}",
      'q[lib_siglum_with_integer]' => 'lib_siglum:D-F'
    )
  end

  it 'preserves reserved characters and Unicode as values rather than URL syntax' do
    value = 'Óscar & Co. + "A/B" #1?=50%'
    siglum = 'D-F & Annex+1'
    url = capture_picker_url(value: value, siglum: siglum)
    query = URI.decode_www_form(url.query).to_h

    expect(url.fragment).to be_nil
    expect(query['q[title_cont]']).to eq(value)
    expect(query['q[lib_siglum_with_integer]']).to eq("lib_siglum:#{siglum}")
    expect(query['order']).to eq('id_desc')
    expect(query.size).to eq(6)
  end

  it 'prevents search text from injecting additional GET parameters' do
    value = 'Mass&order=id_asc&q[lib_siglum_with_integer]=lib_siglum:OTHER#end'
    url = capture_picker_url(value: value)
    query = URI.decode_www_form(url.query).to_h

    expect(query['q[title_cont]']).to eq(value)
    expect(query['q[lib_siglum_with_integer]']).to eq('lib_siglum:D-F')
    expect(query['order']).to eq('id_desc')
    expect(url.fragment).to be_nil
  end

  it 'keeps other picker controllers free of the Source-specific default sort' do
    url = capture_picker_url(controller: 'people')
    query = URI.decode_www_form(url.query).to_h

    expect(url.path).to eq('/admin/people')
    expect(query).not_to have_key('order')
  end
end
