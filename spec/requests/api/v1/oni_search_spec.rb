require 'rails_helper'

# The Oni search spans the Collection, Item and Essence indices at once, so every declared sort
# must resolve to a field mapped in all three, or OpenSearch raises a query_shard_exception (500).
describe 'Oni search sorting', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:collection) { create(:collection, :reindex) }

  def entity_ids(response) = response.parsed_body['entities'].pluck('id')

  context 'with a collection and an item' do
    before { create(:item, :reindex, collection:) }

    %w[relevance id identifier name originatedOn createdAt updatedAt].each do |sort|
      %w[asc desc].each do |order|
        it "accepts the #{sort} sort in #{order} order" do
          post search_path, params: { query: '', sort:, order: }

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body['total']).to eq(2)
        end
      end
    end

    %w[title originated_on created_at not_a_field].each do |sort|
      it "rejects the undeclared #{sort} sort with a 400 ValidationError" do
        post search_path, params: { query: '', sort: }

        expect(response).to have_http_status(:bad_request)
        expect_valid_against_schema(response.parsed_body, 'ValidationError')
        expect(response.parsed_body.dig('error', 'message')).to include(sort)
        expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'sort'))
      end
    end
  end

  it 'always ranks relevance best match first, whatever the order' do
    create(:item, :reindex, collection:, title: 'Kurrama kurrama songs', description: 'Kurrama')
    create(:item, :reindex, collection:, title: 'Assorted recordings', description: 'One short kurrama word among many other words here')

    post search_path, params: { query: 'kurrama', sort: 'relevance', order: 'asc' }

    scores = response.parsed_body['entities'].map { |entity| entity.dig('searchExtra', 'score') }
    expect(scores.size).to eq(2)
    expect(scores.first).to be > scores.last
  end

  # Inserted out of identifier order, so an order that merely follows the index can't pass.
  {
    'originatedOn' => { originated_on: Date.new(1965, 3, 1) },
    'name' => { title: 'Same title' }
  }.each do |sort, shared|
    %w[asc desc].each do |order|
      it "pages a #{sort} #{order} sort over tied values in a stable order, broken on the identifier" do
        identifiers = %w[004 002 007 001 005 003 006]
        items = identifiers.map { |identifier| create(:item, :reindex, collection:, identifier:, **shared) }
        expected = items.sort_by(&:identifier).map { |item| repository_item_url(collection, item) }
        expected.reverse! if order == 'desc'

        seen = (0..3).flat_map do |page|
          post search_path, params: { query: '', filters: { entity_type: ['Item'] }, sort:, order:, limit: 2, offset: page * 2 }
          entity_ids(response)
        end

        expect(seen).to eq(expected)
      end
    end
  end

  # Per the RO-Crate search spec, `filters` is an object mapping field names to arrays of strings.
  # A client sending `filters` as a top-level array used to reach filters.key?(...) in the validator
  # and raise NoMethodError -> HTTP 500. It must be rejected as invalid input instead (NABU-N9).
  it 'returns 400 (not a 500) when filters is an array rather than an object' do
    post search_path, params: { query: '*', filters: ['2020-01-01T00:00:00.000Z TO 2021-01-01T00:00:00.000Z'] }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig('error', 'message')).to include('Filters must be an object')
  end

  # A valid filters object arrives as ActionController::Parameters (not a plain Hash), so the
  # validator must accept it rather than rejecting it as "must be an object" (NABU-N9).
  it 'returns 200 when passing a valid filter object' do
    post search_path, params: { searchType: 'basic', query: '', limit: 50, offset: 0, filters: { collection_title: ['Moo'] } }

    expect(response).to have_http_status(:ok)
  end
end
