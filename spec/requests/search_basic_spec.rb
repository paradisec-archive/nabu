require 'rails_helper'

describe 'Nabu basic search', :no_catalog_upload, :search, type: :request do
  let(:collection) { create(:collection, :reindex, identifier: 'AA1', private: false) }

  before { sign_in create(:admin_user) }

  describe 'identifiers' do
    let!(:item) { create(:item, :reindex, collection:, identifier: '001') }

    it 'goes to an item from its full identifier' do
      get search_items_path(search: 'AA1-001')

      expect(response).to redirect_to(collection_item_path(collection, item))
    end

    it 'finds an item by the start of its full identifier' do
      get search_items_path(search: 'AA1-0')

      expect(response.body).to include(item_link(item))
    end

    it 'finds a collection by its identifier' do
      get search_collections_path(search: 'AA1')

      expect(response.body).to include(collection_link(collection))
    end
  end

  describe 'word forms' do
    it 'finds other English forms of a word' do
      item = create(:item, :reindex, collection:, title: 'Wallaby songs')
      coll = create(:collection, :reindex, private: false, title: 'Wallaby songs')

      get search_items_path(search: 'song')
      expect(response.body).to include(item_link(item))

      get search_collections_path(search: 'song')
      expect(response.body).to include(collection_link(coll))
    end

    it 'does not match a misspelt word' do
      item = create(:item, :reindex, collection:, title: 'Wallaby songs')
      coll = create(:collection, :reindex, private: false, title: 'Wallaby songs')

      get search_items_path(search: 'walaby')
      expect(response.body).not_to include(item_link(item))

      get search_collections_path(search: 'walaby')
      expect(response.body).not_to include(collection_link(coll))
    end

    it 'ignores accents' do
      item = create(:item, :reindex, collection:, title: 'Wāru story')

      get search_items_path(search: 'waru')

      expect(response.body).to include(item_link(item))
    end
  end

  describe 'collection paperwork fields' do
    let!(:paperwork) do
      create(:collection, :reindex, private: false, media: 'Reels wombatmedia', tape_location: 'Shelf wombatshelf', metadata_source: 'Card wombatcard')
    end

    it 'does not find a collection by them' do
      %w[wombatmedia wombatshelf wombatcard].each do |word|
        get search_collections_path(search: word)
        expect(response.body).not_to include(collection_link(paperwork))
      end
    end

    it 'still finds a collection by them in advanced search' do
      { media: 'wombatmedia', tape_location: 'wombatshelf', metadata_source: 'wombatcard' }.each do |field, word|
        get advanced_search_collections_path(field => word)
        expect(response.body).to include(collection_link(paperwork))
      end
    end
  end
end
