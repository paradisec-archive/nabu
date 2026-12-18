module SearchResultLinks
  def item_link(item)
    %(href="#{collection_item_path(item.collection, item)}")
  end

  def collection_link(collection)
    %(href="#{collection_path(collection)}")
  end
end

RSpec.configure do |config|
  config.include SearchResultLinks, type: :request
end
