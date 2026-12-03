require 'rails_helper'

# entity_type buckets are named by PCDM URI and labelled with the API's names (an Essence is a File).
# The spec requires every facet value to also work as a filter, so a bucket name must round-trip.
describe 'Oni search entity_type facet', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }

  let(:collection) { create(:collection, :reindex, private: false) }
  let(:item) { create(:item, :reindex, collection:, private: false) }

  before do
    create(:essence, :reindex, item:, filename: 'moo.wav', mimetype: 'audio/wav', size: 16)
  end

  def facet_names
    response.parsed_body.dig('facets', 'entity_type').map { |bucket| bucket['name'] }
  end

  it 'names entity_type buckets by PCDM URI and labels them Collection, Item and File' do
    post search_path, params: { query: '' }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('facets', 'entity_type')).to contain_exactly(
      { 'name' => 'http://pcdm.org/models#Collection', 'label' => 'Collection', 'count' => 1 },
      { 'name' => 'http://pcdm.org/models#Object', 'label' => 'Item', 'count' => 1 },
      { 'name' => 'http://schema.org/MediaObject', 'label' => 'File', 'count' => 1 }
    )
    expect_valid_against_schema(response.parsed_body['facets'], "#{RoCrateApiSchema::SEARCH_RESPONSE}/properties/facets")
  end

  it 'filters on the bucket name' do
    post search_path, params: { query: '', filters: { entity_type: ['http://schema.org/MediaObject'] } }

    expect(response).to have_http_status(:ok)
    expect(facet_names).to contain_exactly('http://schema.org/MediaObject')
    expect(response.parsed_body['entities'].map { |entity| entity.dig('identifiers', 'filename') }).to contain_exactly('moo.wav')
  end

  it 'still filters on the internal and public names' do
    %w[Essence File].each do |name|
      post search_path, params: { query: '', filters: { entity_type: [name] } }
      expect(facet_names).to contain_exactly('http://schema.org/MediaObject')
    end

    post search_path, params: { query: '', filters: { entity_type: ['Item'] } }
    expect(facet_names).to contain_exactly('http://pcdm.org/models#Object')
  end

  it 'rejects an unknown entity_type with a 400' do
    post search_path, params: { query: '', filters: { entity_type: ['Widget'] } }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig('error', 'message')).to include('Widget')
  end
end
