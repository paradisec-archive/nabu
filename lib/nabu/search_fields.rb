module Nabu
  module SearchFields
    PUBLIC_TEXT = %w[
      access_narrative
      collector_name countries
      data_categories data_types description dialect discourse_type_name
      extracted_text
      field_of_research filename full_identifier
      identifier
      language language_labels
      media metadata_source original_media orthographic_notes
      region
      tape_location title university_name
    ].freeze

    # Exact match only: these feed filters, sorts and facets, never free text. Shared by every index, as a
    # cross-index sort fails unless the field is mapped the same in each.
    KEYWORD = %w[
      access_condition_name collector_sortname content_languages encodingFormat entity_type
      full_identifier_sort identifier_sort languages mimetype operator_name
      root_collection_label rootCollection title_sort
    ].freeze

    KEYWORD_MAPPING = { type: 'keyword', ignore_above: 30_000 }.freeze
    KEYWORD_MAPPINGS = KEYWORD.to_h { |field| [field.to_sym, KEYWORD_MAPPING] }.freeze
  end
end
