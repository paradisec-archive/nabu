module Nabu
  module SearchFields
    PUBLIC_TEXT = %w[
      access_condition_name access_narrative
      collection_identifier collector_name collector_sortname content_languages countries country_codes
      data_categories data_types description dialect discourse_type_name
      encodingFormat entity_type extracted_text
      field_of_research filename full_identifier full_identifier_sort
      identifier identifier_sort item_identifier
      language language_labels languages languages_with_code
      media metadata_source mimetype operator_name original_media orthographic_notes
      region root_collection_label rootCollection
      subject_languages tape_location title title_sort university_name
    ].freeze
  end
end
