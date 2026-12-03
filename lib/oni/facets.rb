module Oni
  # Builds the aggregations for the facets declared in SearchCapabilities::FACETS and renders their
  # results in the RO-Crate API shape: every declared facet present, string facets cut to their
  # requested size, and the cut ones listed in incompleteFacets.
  class Facets
    DATE_HISTOGRAM = { calendar_interval: 'year', format: 'yyyy', min_doc_count: 1 }.freeze

    # facet_size: the request's facetSize, already validated, keyed by facet name.
    def initialize(facet_size = {})
      @facet_size = facet_size || {}
    end

    def size_for(key)
      @facet_size[key] || SearchCapabilities::FACET_SIZE[:default]
    end

    # For Searchkick's aggs: option. String facets fetch one value more than they return, so a cut
    # facet can be told apart from one that exactly fills its size.
    def searchkick_aggs
      SearchCapabilities::FACETS.keys.to_h do |key|
        [key, date_facet?(key) ? date_agg(key) : string_agg(key)]
      end
    end

    # Raw aggregations for body_options[:aggs], which Searchkick passes through unwrapped.
    def body_aggs
      {}
    end

    def render(aggs)
      incomplete = []

      facets = SearchCapabilities::FACETS.keys.to_h do |key|
        buckets = aggs.dig(key, 'buckets') || []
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
      { limit:, order: [{ _count: 'desc' }, { _key: 'asc' }], shard_size: [limit * 3, 100].max }
    end

    def date_value(bucket)
      { name: bucket['key_as_string'], count: bucket['doc_count'] }
    end

    def string_value(key, bucket)
      name = key == 'entity_type' ? EntityType.to_public(bucket['key']) : bucket['key'].to_s
      facet_value(name:, count: bucket['doc_count'])
    end

    def facet_value(name:, count:, label: nil)
      { name:, label: (label unless label == name), count: }.compact
    end
  end
end
