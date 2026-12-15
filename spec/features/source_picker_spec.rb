require 'rails_helper'

RSpec.describe 'Source selection window', type: :feature, js: true do
  it 'opens newest-first and preserves the selected record type and library' do
    login_as create(:admin, workgroups: []), scope: :user
    visit new_admin_source_path(new_record_type: 'source')
    page.execute_script(<<~JS)
      window.open = function(url) { window.capturedPickerUrl = url; return {closed: false}; };
      var button = $('.new_window_select[title="Search Composite"]').first();
      button.data('selection-lib-siglum', 'D-F');
      button.trigger('mousedown').trigger('click');
      clearInterval(_interval);
      $('#wrapper').unblock();
      _child = null;
      _nw_destination = null;
    JS
    url = URI.parse(page.evaluate_script('window.capturedPickerUrl'))
    query = URI.decode_www_form(url.query).to_h

    expect(url.path).to eq('/admin/sources')
    expect(query).to include(
      'select' => 'true', 'page' => '1', 'order' => 'id_desc',
      'q[record_type_with_integer]' => "record_type:#{MarcSource::RECORD_TYPES[:composite_volume]}",
      'q[lib_siglum_with_integer]' => 'lib_siglum:D-F'
    )
  end
end
