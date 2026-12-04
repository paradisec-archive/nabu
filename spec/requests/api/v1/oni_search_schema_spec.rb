require 'rails_helper'

describe 'Oni search response schema', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:pacific) { { north_limit: -17, south_limit: -18, west_limit: 168, east_limit: 169 } }
  let(:bounding_box) { { topRight: { lat: 0, lng: 180 }, bottomLeft: { lat: -40, lng: 100 } } }

  before do
    language = create(:language, name: 'Bislama', code: 'bis')
    collection = create(:collection, :reindex, languages: [language], **pacific)
    create(:collection, :reindex, identifier: 'OTHER', **pacific)
    item = create(:item, :reindex, collection:, content_languages: [language], originated_on: Date.new(1980, 6, 1), **pacific)
    create(:sound_essence, :reindex, item:)
  end

  it 'returns collections, items and files that conform to the 0.6.0 schema' do
    post search_path, params: { query: '' }, as: :json

    body = response.parsed_body
    expect(body['entities'].pluck('entityType')).to include(
      'http://pcdm.org/models#Collection', 'http://pcdm.org/models#Object', 'http://schema.org/MediaObject'
    )
    expect_valid_against_schema(body, RoCrateApiSchema::SEARCH_RESPONSE)
  end

  # Metadata is CC BY-NC-SA 4.0, as the catalogue pages' licence footer states; content is under the Conditions of Access.
  it 'licenses metadata and content as the catalogue pages publish' do
    post search_path, params: { query: '' }, as: :json

    expect(response.parsed_body['entities']).to all(include(
      'metadataLicenseId' => 'http://creativecommons.org/licenses/by-nc-sa/4.0/',
      'contentLicenseId' => terms_url
    ))
  end

  it 'returns labelled facets, incompleteFacets and a geohash grid that conform to the 0.6.0 schema' do
    post search_path, params: { query: '', boundingBox: bounding_box, geohashPrecision: 2, facetSize: { rootCollection: 1 } }, as: :json

    body = response.parsed_body
    expect(response).to have_http_status(:ok)
    expect(body['facets']['entity_type']).to all(include('label'))
    expect(body['facets']['languages_with_code']).to all(include('label'))
    expect(body['incompleteFacets']).to include('rootCollection')
    expect(body['geohashGrid']).to be_present
    expect_valid_against_schema(body, RoCrateApiSchema::SEARCH_RESPONSE)
  end

  it 'returns facets and a total but no entities for limit 0, conforming to the 0.6.0 schema' do
    post search_path, params: { query: '', limit: 0 }, as: :json

    body = response.parsed_body
    expect(body['entities']).to eq([])
    expect(body['total']).to eq(4)
    expect_valid_against_schema(body, RoCrateApiSchema::SEARCH_RESPONSE)
  end
end
