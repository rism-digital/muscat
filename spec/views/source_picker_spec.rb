require 'rails_helper'

RSpec.describe 'editor/_tag_header_buttons', type: :view do
  def picker_buttons(record_type:, persisted:, siglum: 'D-F')
    source = Source.new(record_type: record_type, lib_siglum: siglum)
    allow(source).to receive(:persisted?).and_return(persisted)
    assign(:item, source)
    assign(:editor_profile, EditorConfiguration.get_default_layout(source))
    assign(:current_user, double(has_any_role?: true))

    render partial: 'editor/tag_header_buttons', locals: { tag_name: '773', empty_header: false, imported: false }
    Nokogiri::HTML(rendered).css('a.new_window_select')
  end

  it 'passes the saved source siglum to both Collection and Composite buttons' do
    buttons = picker_buttons(record_type: MarcSource::RECORD_TYPES[:source], persisted: true)
    expect(buttons.map { |button| button['title'] }).to eq(['Search Collection', 'Search Composite'])
    expect(buttons.map { |button| button['data-selection-lib-siglum'] }).to eq(['D-F', 'D-F'])
  end

  it 'passes the saved collection siglum to its Composite button' do
    buttons = picker_buttons(record_type: MarcSource::RECORD_TYPES[:collection], persisted: true)
    expect(buttons.size).to eq(1)
    expect(buttons.first['data-selection-lib-siglum']).to eq('D-F')
  end

  it 'leaves unsaved records and records without sigla unrestricted' do
    [
      { record_type: MarcSource::RECORD_TYPES[:source], persisted: false },
      { record_type: MarcSource::RECORD_TYPES[:source], persisted: true, siglum: '' }
    ].each do |options|
      buttons = picker_buttons(**options)
      expect(buttons.map { |button| button['data-selection-lib-siglum'] }.uniq).to eq([''])
    end
  end
end
