require 'rails_helper'

describe Nabu::SearchFields do
  let(:keyword_only) { Language::SEARCH_MAPPINGS.keys.map(&:to_s) }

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
      unlisted = text_fields(record) - described_class::PUBLIC_TEXT - staff - advanced - keyword_only

      expect(unlisted).to be_empty, "#{record.class} indexes text fields in no list: #{unlisted.join(', ')}"
      expect(described_class::PUBLIC_TEXT & staff).to be_empty
    end
  end
end
