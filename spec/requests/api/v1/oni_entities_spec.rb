require 'rails_helper'

describe 'Oni entities sorting', :no_catalog_upload, type: :request do
  let(:entities_path) { '/api/v1/oni/entities' }
  let(:collection) { create(:collection, title: 'Same title') }

  def entity_ids(response) = response.parsed_body['entities'].pluck('id')

  context 'with a collection and an item' do
    before { create(:item, collection:) }

    %w[id identifier name originatedOn createdAt updatedAt].each do |sort|
      %w[asc desc].each do |order|
        it "accepts the #{sort} sort in #{order} order" do
          get entities_path, params: { sort:, order: }

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body['total']).to eq(2)
        end
      end
    end

    %w[relevance title originated_on created_at not_a_field].each do |sort|
      it "rejects the #{sort} sort with a 400 ValidationError" do
        get entities_path, params: { sort: }

        expect(response).to have_http_status(:bad_request)
        expect_valid_against_schema(response.parsed_body, 'ValidationError')
        expect(response.parsed_body.dig('error', 'message')).to include(sort)
        expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'sort'))
      end
    end
  end

  it 'sorts by id when no sort is given' do
    zebra = create(:item, collection:, title: 'Zebra')
    aardvark = create(:item, collection:, title: 'Aardvark')

    get entities_path

    expect(entity_ids(response)).to eq([
      repository_collection_url(collection),
      repository_item_url(collection, zebra),
      repository_item_url(collection, aardvark)
    ])
  end

  %w[id identifier].each do |sort|
    it "sorts #{sort} by identifier with numbers in numeric order, like /search" do
      aa10 = create(:collection, identifier: 'AA10')
      aa2 = create(:collection, identifier: 'AA2')

      get entities_path, params: { sort:, entityType: 'http://pcdm.org/models#Collection' }

      expect(entity_ids(response)).to eq([repository_collection_url(aa2), repository_collection_url(aa10)])
    end
  end

  it 'lists the files of the item named by memberOf' do
    item = create(:item, collection:)
    essence = create(:essence, item:, size: 1_234)
    create(:essence, item: create(:item, collection:), size: 1_234)

    get entities_path, params: { memberOf: repository_item_url(collection, item) }

    expect(response).to have_http_status(:ok)
    expect(entity_ids(response)).to eq([repository_essence_url(collection, item, essence.filename)])
  end

  # Inserted out of identifier order, so ties must fall back to creation order (entities.id).
  {
    'originatedOn' => { originated_on: Date.new(1965, 3, 1) },
    'name' => { title: 'Same title' }
  }.each do |sort, shared|
    %w[asc desc].each do |order|
      it "pages a #{sort} #{order} sort over tied values in a stable order, broken on id" do
        items = %w[004 002 007 001 005 003 006].map { |identifier| create(:item, collection:, identifier:, **shared) }
        expected = items.map { |item| repository_item_url(collection, item) }
        expected.reverse! if order == 'desc'

        seen = (0..3).flat_map do |page|
          get entities_path, params: { memberOf: repository_collection_url(collection), sort:, order:, limit: 2, offset: page * 2 }
          entity_ids(response)
        end

        expect(seen).to eq(expected)
      end
    end
  end
end
