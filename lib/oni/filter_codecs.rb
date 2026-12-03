module Oni
  # For filters whose facet names aren't the indexed values: facet_name and facet_label turn an indexed
  # value into a FacetValue's, indexed_value turns a filter value back into the indexed one.
  module FilterCodecs
    # Named by PCDM URI; filters also accept the public and internal names.
    module EntityType
      def self.facet_name(value, _collection_urls) = Oni::EntityType.to_pcdm(value)

      def self.facet_label(value) = Oni::EntityType.to_public(value)

      def self.indexed_value(name, _collection_urls) = Oni::EntityType.normalise(name)
    end

    # Indexed by collection identifier, named by the collection's Entity id.
    module RootCollection
      def self.facet_name(identifier, collection_urls) = collection_urls.collection_id(identifier)

      def self.facet_label(_identifier) = nil

      def self.indexed_value(name, collection_urls) = collection_urls.collection_identifier_from(name) || name
    end
  end
end
