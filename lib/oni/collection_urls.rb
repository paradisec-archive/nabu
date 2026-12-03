module Oni
  # A request's collection Entity ids. pattern is repository_collection_url with IDENTIFIER as the
  # identifier, so ids are built by joining rather than with a url_for per collection.
  class CollectionUrls
    IDENTIFIER = '(.*)'.freeze

    def initialize(pattern)
      @pattern = pattern
      @prefix = pattern.delete_suffix(IDENTIFIER)
    end

    def collection_id(identifier)
      "#{@prefix}#{identifier}"
    end

    def collection_identifier_from(url)
      url.match(@pattern)&.[](1)
    end
  end
end
