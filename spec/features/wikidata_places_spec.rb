require 'rails_helper'

RSpec.describe 'Wikidata place import', type: :feature, js: true do
  let(:user) { FactoryBot.create(:editor) }

  before do
    login_as user, scope: :user
    visit new_admin_person_path
  end

  def import_fields(fields)
    page.execute_script(<<~JS, { fields: fields })
      var panel = $('#wikidata-fetch-form');
      _marc_editor_update_from_json(arguments[0], panel.data('protected-tags'), true, panel.data('fill-empty-subfields'));
    JS
  end

  def imported_field(tag, values)
    { tag: tag, type: 'datafield', subfields: values.map { |code, content| { code: code, content: content } } }
  end

  def field_value(tag, subfield)
    page.evaluate_script("$('.marc_editor_tag_block[data-tag=\"#{tag}\"] .tag_toplevel_container [data-subfield=\"#{subfield}\"]').first().val()")
  end

  it 'fills empty template fields without duplicate occurrences or empty-field warnings' do
    fields = [
      imported_field('100', 'a' => 'Chiletti, Antonio Maria', 'd' => '1826-1867'),
      imported_field('375', 'a' => 'male'), imported_field('678', 'a' => '1826-1867')
    ]
    import_fields(fields)
    import_fields(fields)

    %w[375 678].each do |tag|
      expect(page).to have_css(".tag_toplevel_container[data-tag='#{tag}']", count: 1, visible: :all)
    end
    expect(field_value('375', 'a')).to eq('male')
    expect(field_value('678', 'a')).to eq('1826-1867')
    expect(field_value('100', 'd')).to eq('1826-1867')
    page.execute_script(<<~JS)
      warningList = [];
      $('.tag_toplevel_container[data-tag="375"] [data-subfield="a"], .tag_toplevel_container[data-tag="678"] [data-subfield="a"]').each(function() {
        marc_validate_presence($(this).val(), this, null, true);
      });
    JS
    expect(page.evaluate_script('warningList.length')).to eq(0)

    import_fields([imported_field('375', 'a' => 'female'), imported_field('678', 'a' => 'Another date note')])
    expect(page).to have_css(".tag_toplevel_container[data-tag='375']", count: 1, visible: :all)
    expect(field_value('375', 'a')).to eq('male')
    expect(page).to have_css(".tag_toplevel_container[data-tag='678']", count: 2, visible: :all)
  end

  it 'fills only missing life dates on an existing person and preserves populated data' do
    allow_any_instance_of(Person).to receive(:reindex)
    marc_source = <<~'MARC'
      =001  41000001
      =100  1#$aExisting, Person
      =375  ##$afemale
      =678  ##$aLocal date note
    MARC
    person = create(:person, user: user, marc_source: marc_source)
    visit edit_admin_person_path(person)
    expect(field_value('375', 'a')).to eq('female')

    import_fields([
      imported_field('100', 'a' => 'Imported, Name', 'd' => '1826-1867'),
      imported_field('375', 'a' => 'male'),
      imported_field('678', 'a' => '1826-1867')
    ])
    expect(field_value('100', 'a')).to eq('Existing, Person')
    expect(field_value('100', 'd')).to eq('1826-1867')
    expect(field_value('375', 'a')).to eq('female')
    expect(field_value('678', 'a')).to eq('Local date note')

    import_fields([imported_field('100', 'a' => 'Another, Name', 'd' => '1800-1900')])
    expect(field_value('100', 'a')).to eq('Existing, Person')
    expect(field_value('100', 'd')).to eq('1826-1867')
    expect(page).to have_css(".tag_toplevel_container[data-tag='100']", count: 1, visible: :all)
  end

  it 'requires confirmation for new places while keeping existing places linked' do
    fields = [
      { tag: '551', type: 'datafield', subfields: [
        { code: 'a', content: 'New birthplace' },
        { code: 'i', content: 'go' },
        { code: '0', content: 'IMPORT-NEW' }
      ] },
      { tag: '551', type: 'datafield', subfields: [
        { code: '0', content: 'IMPORT-NEW' },
        { code: 'a', content: 'New death place' },
        { code: 'i', content: 'so' }
      ] },
      { tag: '551', type: 'datafield', subfields: [
        { code: 'a', content: 'Existing place' },
        { code: 'i', content: 'go' },
        { code: '0', content: '123' }
      ] }
    ]

    page.execute_script('_marc_editor_update_from_json(arguments[0], [], true)', { fields: fields })

    places = all(".tag_toplevel_container[data-tag='551']", count: 3)
    places.first(2).each do |place|
      expect(place).to have_css('.checkbox_confirmation', text: 'Confirm the insertion of a new value')
      expect(place).to have_css('.autocomplete_new_window.serialize_marc.new_autocomplete')
      expect(place).to have_css('.autocomplete_target:not(.serialize_marc):not(.validate_551_0)', visible: :all)
      checkbox = place.find('.creation_checkbox')
      expect(checkbox).not_to be_checked
      expect(page.evaluate_script('marc_validate_new_creation("", arguments[0])', checkbox)).to be(false)
      checkbox.check
      expect(page.evaluate_script('marc_validate_new_creation("", arguments[0])', checkbox)).to be(true)
    end

    expect(places.last).not_to have_css('.checkbox_confirmation')
    expect(places.last).to have_css('.autocomplete_target.serialize_marc[value="123"]', visible: :all)
    expect(places.last).not_to have_css('.autocomplete_new_window.serialize_marc')
  end
end
