require 'rails_helper'

describe 'Oni search facets', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:collection) { create(:collection, :reindex) }

  def facet(key) = response.parsed_body.dig('facets', key)

  def facet_names(key) = facet(key).pluck('name')

  def expect_facets_valid
    expect_valid_against_schema(response.parsed_body['facets'], "#{RoCrateApiSchema::SEARCH_RESPONSE}/properties/facets")
    expect_valid_against_schema(response.parsed_body['incompleteFacets'], "#{RoCrateApiSchema::SEARCH_RESPONSE}/properties/incompleteFacets")
  end

  def item_identifiers
    response.parsed_body['entities'].filter_map { |entity| entity.dig('identifiers', 'itemIdentifier') }
  end

  describe 'originatedOn' do
    before do
      create(:item, :reindex, collection:, identifier: 'NEW', originated_on: Date.new(1999, 8, 1))
      create(:item, :reindex, collection:, identifier: 'OLD', originated_on: Date.new(1965, 3, 1))
      create(:item, :reindex, collection:, identifier: 'MID', originated_on: Date.new(1980, 6, 1))
    end

    it 'names buckets by four-digit year, oldest first' do
      post search_path, params: { query: '', filters: { entity_type: ['Item'] } }

      expect(facet('originatedOn')).to eq([
        { 'name' => '1965', 'count' => 1 },
        { 'name' => '1980', 'count' => 1 },
        { 'name' => '1999', 'count' => 1 }
      ])
      expect_facets_valid
    end

    it "narrows results to one year's records with a year range" do
      post search_path, params: { query: '', filters: { entity_type: ['Item'], originatedOn: { gte: '1980-01-01', lte: '1980-12-31' } } }, as: :json

      expect(item_identifiers).to contain_exactly('MID')
    end
  end

  describe 'rootCollection' do
    let(:twin) { create(:collection, :reindex, identifier: 'TWIN', title: collection.title) }

    before do
      create(:item, :reindex, collection:, identifier: 'FIRST')
      create(:item, :reindex, collection: twin, identifier: 'SECOND')
    end

    it 'names buckets by collection Entity id and labels them with identifier and title, one per collection' do
      post search_path, params: { query: '', filters: { entity_type: ['Item'] } }

      expect(facet('rootCollection')).to contain_exactly(
        { 'name' => "http://catalog.paradisec.org.au/repository/#{collection.identifier}", 'label' => "#{collection.identifier} - #{collection.title}", 'count' => 1 },
        { 'name' => 'http://catalog.paradisec.org.au/repository/TWIN', 'label' => "TWIN - #{collection.title}", 'count' => 1 }
      )
      expect_facets_valid
    end

    it "filters on a bucket name, the same id as an Entity's rootCollection" do
      post search_path, params: { query: '', filters: { entity_type: ['Item'], rootCollection: ['http://catalog.paradisec.org.au/repository/TWIN'] } }

      expect(item_identifiers).to contain_exactly('SECOND')
      expect(response.parsed_body['entities'].first.dig('rootCollection', 'id')).to eq('http://catalog.paradisec.org.au/repository/TWIN')
    end
  end

  describe 'facet sizes' do
    before do
      11.times do |n|
        create(:item, :reindex, collection:, collector: create(:user, first_name: format('Collector%02d', n)))
      end
    end

    it 'returns the default 10 values and lists the cut facet in incompleteFacets' do
      post search_path, params: { query: '', filters: { entity_type: ['Item'] } }, as: :json

      expect(facet('collector_name').size).to eq(10)
      expect(response.parsed_body['incompleteFacets']).to include('collector_name')
      expect_facets_valid
    end

    it 'returns more values when facetSize asks for them, and the facet is complete' do
      post search_path, params: { query: '', filters: { entity_type: ['Item'] }, facetSize: { collector_name: 20 } }, as: :json

      expect(facet('collector_name').size).to eq(11)
      expect(response.parsed_body['incompleteFacets']).not_to include('collector_name')
    end
  end

  it 'orders string buckets by count, highest first, with ties by name' do
    %w[Bravo Alpha Charlie Charlie].each do |first_name|
      create(:item, :reindex, collection:, collector: create(:user, first_name:, last_name: 'Smith'))
    end

    post search_path, params: { query: '', filters: { entity_type: ['Item'] } }, as: :json

    expect(facet('collector_name')).to eq([
      { 'name' => 'Charlie Smith', 'count' => 2 },
      { 'name' => 'Alpha Smith', 'count' => 1 },
      { 'name' => 'Bravo Smith', 'count' => 1 }
    ])
  end

  {
    'a size above the maximum' => { collector_name: 10_001 },
    'a size below 1' => { collector_name: 0 },
    'a non-integer size' => { collector_name: 'ten' },
    'a date facet' => { originatedOn: 20 },
    'an undeclared facet' => { not_a_facet: 20 },
    'a filter that is not a facet' => { full_identifier: 20 }
  }.each do |description, facet_size|
    it "rejects facetSize for #{description} with a 400 ValidationError" do
      post search_path, params: { query: '', facetSize: facet_size }, as: :json

      expect(response).to have_http_status(:bad_request)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'facetSize'))
    end
  end

  it 'rejects a facetSize that is not an object' do
    post search_path, params: { query: '', facetSize: [10] }, as: :json

    expect(response).to have_http_status(:bad_request)
  end

  it 'includes every declared facet as [] when nothing matches' do
    get '/api/v1/oni/capabilities'
    declared = response.parsed_body.dig('search', 'facets').keys

    post search_path, params: { query: 'nothingmatchesthis' }, as: :json

    expect(response.parsed_body['total']).to eq(0)
    expect(response.parsed_body['facets']).to eq(declared.index_with { [] })
    expect(response.parsed_body['incompleteFacets']).to eq([])
    expect_facets_valid
  end

  it 'still filters on full_identifier, which is no longer a facet' do
    create(:item, :reindex, collection:, identifier: 'KEEP')
    create(:item, :reindex, collection:, identifier: 'DROP')

    post search_path, params: { query: '', filters: { full_identifier: ["#{collection.identifier}-KEEP"] } }, as: :json

    expect(item_identifiers).to contain_exactly('KEEP')
    expect(response.parsed_body['facets'].keys).not_to include('full_identifier', 'collection_title')
  end
end
