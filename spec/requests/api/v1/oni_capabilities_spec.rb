require 'rails_helper'

describe 'Oni capabilities', type: :request do
  let(:capabilities_path) { '/api/v1/oni/capabilities' }

  it 'declares the spec version, the segments extension, and typed search filters and facets' do
    get capabilities_path

    expect(response).to have_http_status(:ok)

    body = response.parsed_body
    expect(body['apiVersion']).to eq('0.6.0')
    expect(body['extensions']).to eq('segments' => {})
    expect(body.dig('search', 'filters', 'originatedOn')).to eq('type' => 'date', 'label' => 'Date originated')
    expect(body.dig('search', 'filters', 'languages_with_code')).to eq('type' => 'string', 'label' => 'Language')
    expect(body.dig('search', 'facets', 'languages_with_code')).to eq('label' => 'Language')
  end

  it 'declares the sorts of each endpoint separately, without relevance' do
    get capabilities_path

    body = response.parsed_body
    expect(body).not_to have_key('sorts')
    expect(body.dig('entities', 'sorts').keys).to contain_exactly('id', 'identifier', 'name', 'originatedOn', 'createdAt', 'updatedAt')
    expect(body.dig('search', 'sorts').keys).to contain_exactly('id', 'identifier', 'name', 'originatedOn', 'createdAt', 'updatedAt')
    expect(body.dig('files', 'sorts').keys).to contain_exactly('id', 'filename', 'createdAt')

    declarations = %w[entities search files].flat_map { |endpoint| body.dig(endpoint, 'sorts').values }
    expect(declarations).to all(match('label' => be_present))
  end

  it 'declares basic search, advanced search with its fields, and geo support' do
    get capabilities_path

    search = response.parsed_body['search']
    expect(search['searchTypes']['basic']).to eq({})
    expect(search.dig('searchTypes', 'advanced', 'fields').keys).to contain_exactly(
      'name', 'description', 'identifier', 'collector', 'languages', 'countries', 'text'
    )
    expect(search.dig('searchTypes', 'advanced', 'fields').values).to all(match('label' => be_a(String)))
    expect(search['geo']).to eq('supported' => true)
  end

  it 'declares facet sizes, and no facets for collection_title or full_identifier' do
    get capabilities_path

    search = response.parsed_body['search']
    expect(search['facetSize']).to eq('default' => 10, 'max' => 10_000)
    expect_valid_against_schema(search['facetSize'], 'FacetSizeCapability')
    expect(search['facets'].keys).not_to include('collection_title', 'full_identifier')
    expect(search['filters'].keys).not_to include('collection_title')
    expect(search['filters']['full_identifier']).to eq('type' => 'string', 'label' => 'Identifier')
  end

  it 'conforms to the RO-Crate API 0.6.0 Capabilities schema' do
    get capabilities_path

    expect_valid_against_schema(response.parsed_body, 'Capabilities')
  end

  it 'declares every facet as a filter, as the spec requires' do
    get capabilities_path

    search = response.parsed_body['search']
    expect(search['filters'].keys).to include(*search['facets'].keys)
  end

  it 'aggregates search results on exactly the facets it declares', :no_catalog_upload, :search do
    get capabilities_path
    declared = response.parsed_body.dig('search', 'facets').keys

    post '/api/v1/oni/search', params: { query: '' }

    expect(response.parsed_body['facets'].keys).to match_array(declared)
  end

  # The spec requires both members of every implementation, read-only ones included.
  it 'declares itself read-only, with no deposit fields beyond the supported flag' do
    get capabilities_path

    expect(response.parsed_body['deposit']).to eq('supported' => false)
  end

  it 'declares a single tombstone policy matching the 404 it actually returns' do
    get capabilities_path

    expect(response.parsed_body['tombstonePolicy']).to eq('404')
  end

  it 'does not leak internal filter declaration fields' do
    get capabilities_path

    response.parsed_body.dig('search', 'filters').each_value do |declaration|
      expect(declaration.keys).to all(be_in(%w[type label]))
    end
  end
end
