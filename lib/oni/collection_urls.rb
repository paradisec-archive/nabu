module Oni
  # Reads identifiers from, and builds, a request's collection and item Entity ids. The templates are
  # repository_collection_url and repository_item_url with IDENTIFIER for each identifier, so ids are
  # built by joining rather than with a url_for per collection.
  class CollectionUrls
    IDENTIFIER = '(.*)'.freeze

    def initialize(collection:, item:)
      @prefix = collection.delete_suffix(IDENTIFIER)
      @collection_pattern = pattern(collection)
      @item_pattern = pattern(item)
    end

    def collection_id(identifier)
      "#{@prefix}#{identifier}"
    end

    def collection_identifier_from(url)
      url.match(@collection_pattern)&.[](1)
    end

    # [collection identifier, item identifier], or nil.
    def item_identifiers_from(url)
      url.match(@item_pattern)&.captures
    end

    private

    def pattern(template)
      /\A#{template.split(IDENTIFIER, -1).map { |part| Regexp.escape(part) }.join('([^/]+)')}\z/
    end
  end
end
