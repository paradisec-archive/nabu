module Oni
  # Single source of truth for what GET /capabilities declares. The search validator derives
  # its accepted filter keys and type rules from FILTERS, and Oni::Facets builds the aggregations
  # from FILTERS' facet declarations, so every facet is also a filter, as the spec requires.
  module SearchCapabilities
    API_VERSION = '0.6.0'.freeze

    # Nabu is read-only: no deposit or RO-Crate write surface. The spec requires the block of
    # every implementation so clients never infer read-only-ness from a missing key, and requires
    # the remaining deposit fields to be omitted when supported is false.
    DEPOSIT = { supported: false }.freeze

    # Deleted URIs are indistinguishable from those that never existed - the Oni controller
    # rescues ActiveRecord::RecordNotFound into a 404 and nothing returns 410. The spec allows
    # one policy per implementation and forbids mixing them.
    TOMBSTONE_POLICY = '404'.freeze

    # One table for /search and /entities: search names the index field (mapped in every index,
    # or the cross-index sort 500s) and its type, entities_column the entities table column.
    SORTS = {
      'id' => { label: 'Identifier', search: { field: 'full_identifier_sort', type: 'keyword' }, entities_column: 'identifier_sort' },
      'identifier' => { label: 'Local identifier', search: { field: 'full_identifier_sort', type: 'keyword' }, entities_column: 'identifier_sort' },
      'name' => { label: 'Name', search: { field: 'title_sort', type: 'keyword' }, entities_column: 'title' },
      'originatedOn' => { label: 'Date originated', search: { field: 'originated_on', type: 'date' }, entities_column: 'originated_on' },
      'createdAt' => { label: 'Date created', search: { field: 'created_at', type: 'date' }, entities_column: 'created_at' },
      'updatedAt' => { label: 'Date updated', search: { field: 'updated_at', type: 'date' }, entities_column: 'updated_at' }
    }.freeze

    DECLARED_SORTS = SORTS.transform_values { |declaration| declaration.slice(:label) }.freeze

    SEARCH_SORT_FIELDS = SORTS.transform_values { |declaration| declaration[:search] }.freeze
    ENTITIES_SORT_COLUMNS = SORTS.transform_values { |declaration| declaration[:entities_column] }.freeze

    # entities.title holds the filename. An entities row can be a backfill, so createdAt uses the essence's own date.
    FILES_SORTS = {
      'id' => { label: 'Identifier', column: 'entities.identifier_sort' },
      'filename' => { label: 'Filename', column: 'entities.title' },
      'createdAt' => { label: 'Date added', column: 'essences.created_at' }
    }.freeze

    DECLARED_FILES_SORTS = FILES_SORTS.transform_values { |declaration| declaration.slice(:label) }.freeze

    # Always available on /search and never on /entities or /files, so the spec forbids declaring it.
    RELEVANCE_SORT = 'relevance'.freeze

    ENTITIES_DEFAULT_SORT = 'id'.freeze
    FILES_DEFAULT_SORT = 'id'.freeze

    # Breaks /search ties so paging is stable; /entities and /files break them on entities.id.
    SORT_TIE_BREAKER = { field: 'full_identifier_sort', type: 'keyword' }.freeze

    # index_fields maps each internal entity_type to the index fields the advanced field searches
    # there; segments also searches extracted-content segments. Both are internal.
    ADVANCED_FIELDS = {
      'name' => { label: 'Name', index_fields: { 'Collection' => %w[title], 'Item' => %w[title], 'Essence' => %w[filename] } },
      'description' => { label: 'Description', index_fields: { 'Collection' => %w[description], 'Item' => %w[description] } },
      'identifier' => {
        label: 'Identifier',
        index_fields: { 'Collection' => %w[full_identifier], 'Item' => %w[full_identifier], 'Essence' => %w[full_identifier] }
      },
      'collector' => {
        label: 'Collector',
        index_fields: { 'Collection' => %w[collector_name], 'Item' => %w[collector_name], 'Essence' => %w[collector_name] }
      },
      'languages' => {
        label: 'Language',
        index_fields: { 'Collection' => %w[language_labels], 'Item' => %w[language_labels], 'Essence' => %w[language_labels] }
      },
      'countries' => { label: 'Country', index_fields: { 'Collection' => %w[countries], 'Item' => %w[countries], 'Essence' => %w[countries] } },
      'text' => { label: 'Text', index_fields: { 'Essence' => %w[extracted_text] }, segments: true }
    }.freeze

    SEARCH_TYPES = {
      'basic' => {},
      'advanced' => { fields: ADVANCED_FIELDS.transform_values { |declaration| declaration.slice(:label) } }
    }.freeze

    GEO = { supported: true }.freeze

    # Only these filter types accept range syntax; a range on any other type is a 400.
    RANGE_TYPES = %w[date number].freeze

    # Internal keys, never published: index_field names the index field filters match where it differs
    # from the public filter key. facet: false makes a filter-only field; a facet hash aggregates field
    # (nested under nested, for several values per record) and labels each value from label_field.
    # codec: a FilterCodecs module, for facet names that aren't the indexed values.
    FILTERS = {
      'languages_with_code' => {
        type: 'string', label: 'Language', index_field: :language_codes,
        facet: { nested: 'language_facet', field: 'language_facet.value', label_field: 'language_facet.label' }
      },
      'countries' => { type: 'string', label: 'Country' },
      'collector_name' => { type: 'string', label: 'Collector' },
      'access_condition_name' => { type: 'string', label: 'Access conditions' },
      'data_categories' => { type: 'string', label: 'Data category' },
      'data_types' => { type: 'string', label: 'Data type' },
      'discourse_type_name' => { type: 'string', label: 'Discourse type' },
      'encodingFormat' => { type: 'string', label: 'Media type' },
      'rootCollection' => {
        type: 'string', label: 'Root collection',
        facet: { field: 'rootCollection', label_field: 'root_collection_label' }, codec: FilterCodecs::RootCollection
      },
      'originatedOn' => { type: 'date', label: 'Date originated', index_field: :originated_on },
      'entity_type' => { type: 'string', label: 'Entity type', codec: FilterCodecs::EntityType },
      'full_identifier' => { type: 'string', label: 'Identifier', facet: false }
    }.freeze

    FACET_SIZE = { default: 10, max: 10_000 }.freeze

    DECLARED_FILTERS = FILTERS.transform_values { |declaration| declaration.slice(:type, :label) }.freeze

    FACETS = FILTERS.reject { |_key, declaration| declaration[:facet] == false }.transform_values { |declaration| declaration.slice(:label) }.freeze

    # The facets a request's facetSize may name; date facets always return every year.
    STRING_FACETS = FACETS.keys.select { |key| FILTERS.dig(key, :type) == 'string' }.freeze

    # The filters accepting range syntax, mapped to the field to query in the indices.
    RANGE_FILTERS = FILTERS
      .select { |_key, declaration| RANGE_TYPES.include?(declaration[:type]) }
      .transform_values { |declaration| declaration.fetch(:index_field) }
      .freeze
  end
end
