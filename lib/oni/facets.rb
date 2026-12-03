module Oni
  # Builds the aggregations for the facets declared in SearchCapabilities::FACETS and renders their
  # results in the RO-Crate API shape: every declared facet present, string facets cut to their
  # requested size, and the cut ones listed in incompleteFacets.
  class Facets
    DATE_HISTOGRAM = { calendar_interval: 'year', format: 'yyyy', min_doc_count: 1 }.freeze

    # Facets whose buckets are named by a stable value and labelled with the text stored beside it.
    # nested: the nested field holding value and label, for facets with several values per record.
    LABELLED = {
      'languages_with_code' => { nested: 'language_facet', field: 'language_facet.value', label_field: 'language_facet.label' },
      'rootCollection' => { field: 'rootCollection', label_field: 'root_collection_label' }
    }.freeze

    # facet_size: the request's facetSize, already validated, keyed by facet name.
    # collection_id: turns a collection identifier into the collection's Entity id.
    def initialize(facet_size = {}, collection_id: ->(identifier) { identifier })
      @facet_size = facet_size || {}
      @collection_id = collection_id
    end

    def size_for(key)
      @facet_size[key] || SearchCapabilities::FACET_SIZE[:default]
    end

    # For Searchkick's aggs: option. String facets fetch one value more than they return, so a cut
    # facet can be told apart from one that exactly fills its size.
    def searchkick_aggs
      SearchCapabilities::FACETS.keys.excluding(LABELLED.keys).to_h do |key|
        [key, date_facet?(key) ? date_agg(key) : string_agg(key)]
      end
    end

    # Raw aggregations for body_options[:aggs], which Searchkick passes through unwrapped. Searchkick's
    # terms aggs can't carry the sub-aggregation that fetches a label.
    def body_aggs
      LABELLED.to_h { |key, declaration| [key, labelled_agg(key, declaration)] }
    end

    def render(aggs)
      incomplete = []

      facets = SearchCapabilities::FACETS.keys.to_h do |key|
        buckets = (LABELLED.dig(key, :nested) ? aggs.dig(key, 'values', 'buckets') : aggs.dig(key, 'buckets')) || []
        next [key, buckets.map { |bucket| date_value(bucket) }] if date_facet?(key)

        size = size_for(key)
        incomplete << key if buckets.size > size
        [key, buckets.first(size).map { |bucket| string_value(key, bucket) }]
      end

      { facets:, incompleteFacets: incomplete }
    end

    private

    def date_facet?(key)
      SearchCapabilities.filter_type(key) == 'date'
    end

    def date_agg(key)
      { date_histogram: DATE_HISTOGRAM.merge(field: SearchCapabilities::FILTERS.dig(key, :index_field).to_s) }
    end

    # Each shard returns its own top values, so cross-index counts near the cut can be off unless
    # shards look well past it.
    def string_agg(key)
      limit = size_for(key) + 1
      { limit:, order: [{ _count: 'desc' }, { _key: 'asc' }], shard_size: shard_size(limit) }
    end

    # A nested facet counts records with reverse_nested and orders by that count.
    def labelled_agg(key, declaration)
      limit = size_for(key) + 1
      count = declaration[:nested] ? 'records' : '_count'
      agg = {
        terms: { field: declaration[:field], size: limit, shard_size: shard_size(limit), order: [{ count => 'desc' }, { _key: 'asc' }] },
        aggs: { label: { terms: { field: declaration[:label_field], size: 1 } } }
      }
      return agg unless declaration[:nested]

      agg[:aggs][:records] = { reverse_nested: {} }
      { nested: { path: declaration[:nested] }, aggs: { values: agg } }
    end

    def shard_size(limit)
      [limit * 3, 100].max
    end

    def date_value(bucket)
      { name: bucket['key_as_string'], count: bucket['doc_count'] }
    end

    def string_value(key, bucket)
      if key == 'entity_type'
        return facet_value(name: EntityType.to_pcdm(bucket['key']), label: EntityType.to_public(bucket['key']), count: bucket['doc_count'])
      end

      label = bucket.dig('label', 'buckets', 0, 'key')
      name = key == 'rootCollection' ? @collection_id.call(bucket['key']) : bucket['key'].to_s
      facet_value(name:, label:, count: bucket.dig('records', 'doc_count') || bucket['doc_count'])
    end

    def facet_value(name:, count:, label: nil)
      { name:, label: (label unless label == name), count: }.compact
    end
  end
end
