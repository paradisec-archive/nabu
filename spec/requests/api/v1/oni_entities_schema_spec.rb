require 'rails_helper'

describe 'Oni entities response schema', :no_catalog_upload, type: :request do
  let(:collection) { create(:collection) }
  let(:item) { create(:item, collection:) }
  let(:essence) { create(:sound_essence, item:) }

  before { essence }

  it 'lists collections, items and files that conform to the 0.5.0 schema' do
    get '/api/v1/oni/entities'

    expect(response.parsed_body['entities'].pluck('entityType')).to include(
      'http://pcdm.org/models#Collection', 'http://pcdm.org/models#Object', 'http://schema.org/MediaObject'
    )
    expect_valid_against_schema(response.parsed_body, '#/paths/~1entities/get/responses/200/content/application~1json/schema')
  end

  it 'returns a single entity that conforms to the 0.5.0 Entity schema' do
    get "/api/v1/oni/entity/#{CGI.escape(repository_item_url(collection, item))}"

    expect(response).to have_http_status(:ok)
    expect_valid_against_schema(response.parsed_body, 'Entity')
  end
end
