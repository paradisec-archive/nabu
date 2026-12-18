# Third-party map viewers (e.g. TLCMap) fetch these cross-site without our session cookie, so they are public
# and list only what the requester can read.
class CollectionFeedsController < ApplicationController
  skip_before_action :authenticate_user!
  skip_before_action :enforce_terms_acceptance
  skip_before_action :require_nabu_access

  def index
    collections = Collection.where(private: false)

    description = 'PARADISEC (Pacific And Regional Archive for DIgital Sources in Endangered Cultures)'
    description << ' curates digital material about small or endangered languages.'

    render json: {
      type: 'FeatureCollection',
      metadata: {
        id: 'PARADISEC',
        name: 'PARADISEC Collections',
        description:,
        url: 'https://catalog.paradisec.org.au',
        public: true,
        publisher: 'Pacific and Regional Archive for Digital Sources in Endangered Cultures (PARADISEC)',
        contact: 'admin@paradisec.org.au'
      },
      display: { basemapGallery: false, info: { display: 'disabled' } },
      features: collections.map { |collection| collection.as_geo_json(repository_collection_url(collection)) }.compact
    }
  end

  def show
    collection = Collection.find_by!(identifier: params[:id])
    authorize! :read, collection

    access_condition = collection.access_condition&.name

    render json: {
      type: 'FeatureCollection',
      metadata: {
        id: collection.full_identifier,
        name: collection.title,
        description: collection.description || '',
        url: repository_collection_url(collection),
        public: true,
        publisher: collection.collector&.name,
        contact: 'admin@paradisec.org.au',
        license: access_condition,
        rights: access_condition
      },
      display: { basemapGallery: false, info: { display: 'disabled' } },
      features: collection.items.accessible_by(current_ability).map { |item| item.as_geo_json(repository_item_url(collection, item)) }.compact
    }
  end
end
