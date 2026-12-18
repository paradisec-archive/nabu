require 'rails_helper'

describe Nabu::SearchFields do
  def keyword_fields(record)
    record.class.searchkick_options[:mappings][:properties].filter_map { |field, mapping| field.to_s if mapping[:type] == 'keyword' }
  end

  def text_fields(record)
    columns = record.class.columns_hash

    record.search_data.filter_map do |key, value|
      key = key.to_s
      strings = value.is_a?(String) || (value.is_a?(Array) && value.any? && value.all?(String))
      text_column = value.blank? && %i[string text].include?(columns[key]&.type)
      key if strings || text_column
    end
  end

  it 'puts every indexed text field in the public list, or its model\'s staff-only list or advanced search boxes' do
    access_condition = create(:access_condition)
    collection = create(:collection, access_condition:, field_of_research: create(:field_of_research))
    item = create(:item, collection:, access_condition:, data_categories: [create(:data_category)], data_types: [create(:data_type)])
    essence = create(:sound_essence, item:, extracted_content: 'Some words', extracted_content_type: 'text')

    [collection.reload, item.reload, essence].each do |record|
      staff = record.class.respond_to?(:search_staff_fields) ? record.class.search_staff_fields.map(&:to_s) : []
      advanced = record.class.respond_to?(:search_text_fields) ? record.class.search_text_fields.map(&:to_s) : []
      unlisted = text_fields(record) - described_class::PUBLIC_TEXT - staff - advanced - keyword_fields(record)

      expect(unlisted).to be_empty, "#{record.class} indexes text fields in no list: #{unlisted.join(', ')}"
      expect(described_class::PUBLIC_TEXT & staff).to be_empty
    end
  end

  it 'filters Nabu advanced search only on fields that are indexed' do
    item = create(:item)

    [item.collection, item].each do |record|
      missing = record.class.search_filter_fields.map(&:to_s) - record.search_data.keys.map(&:to_s)

      expect(missing).to be_empty, "#{record.class} filters on fields it doesn't index: #{missing.join(', ')}"
    end
  end

  it 'keeps exact-match fields out of free text' do
    expect(described_class::PUBLIC_TEXT & described_class::KEYWORD).to be_empty
  end

  it 'indexes none of the fields nothing reads' do
    item = create(:item, subject_languages: [create(:language)], countries: [create(:country)])
    essence = create(:sound_essence, item:)

    expect(item.collection.search_data.keys.map(&:to_s)).not_to include('languages_with_code')
    expect(item.search_data.keys.map(&:to_s))
      .not_to include('languages_with_code', 'subject_languages', 'country_codes', 'id', 'collection_id', 'collection_identifier')
    expect(essence.search_data.keys.map(&:to_s))
      .not_to include('languages_with_code', 'identifier', 'mimetype', 'collector_id', 'operator_id', 'id', 'collection_identifier', 'item_identifier')
  end
end
