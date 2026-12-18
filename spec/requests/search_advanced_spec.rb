require 'rails_helper'

describe 'Nabu advanced search', :no_catalog_upload, :search, type: :request do
  let(:collection) { create(:collection, :reindex, private: false) }

  before { sign_in create(:admin_user) }

  it 'finds an item by agent' do
    agent = create(:user)
    item = create(:item, collection:)
    other = create(:item, collection:)
    ItemAgent.create!(item:, user: agent, agent_role: create(:agent_role))
    item.reload.reindex(refresh: true)
    other.reindex(refresh: true)

    get advanced_search_items_path('agent_ids[]': agent.id)

    expect(response.body).to include(item_link(item))
    expect(response.body).not_to include(item_link(other))
  end

  it 'finds collections with a blank access narrative' do
    blank = create(:collection, :reindex, private: false, access_narrative: '')
    filled = create(:collection, :reindex, private: false, access_narrative: 'Ask the depositor')

    get advanced_search_collections_path(access_narrative_blank: true)

    expect(response.body).to include(collection_link(blank))
    expect(response.body).not_to include(collection_link(filled))
  end

  describe 'item date fields' do
    let!(:item) { create(:item, :reindex, collection:, originated_on: Date.new(1975, 3, 4), digitised_on: Date.new(2001, 5, 6)) }
    let!(:other) { create(:item, :reindex, collection:, originated_on: Date.new(1980, 1, 1), digitised_on: Date.new(2001, 5, 6)) }

    it 'finds by originated on' do
      get advanced_search_items_path(originated_on: '1975-03-04')

      expect(response.body).to include(item_link(item))
      expect(response.body).not_to include(item_link(other))
    end

    it 'finds by digitised on' do
      get advanced_search_items_path(digitised_on: '2001-05-06')

      expect(response.body).to include(item_link(item), item_link(other))
    end

    it 'needs every date given' do
      get advanced_search_items_path(originated_on: '1980-01-01', digitised_on: '2001-05-06')

      expect(response.body).to include(item_link(other))
      expect(response.body).not_to include(item_link(item))
    end

    it 'finds nothing for a date it cannot read' do
      ['sometime', 'March 1975', '1' * 200].each do |value|
        get advanced_search_items_path(originated_on: value)

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include(item_link(item))
      end
    end
  end

  describe 'item text fields' do
    let!(:item) do
      create(:item, :reindex, collection:, url: 'https://example.org/bilbyurl', originated_on_narrative: 'Around bilbynarr time',
                              admin_comment: 'Check bilbycomment later')
    end

    it 'finds by url' do
      get advanced_search_items_path(url: 'bilbyurl')

      expect(response.body).to include(item_link(item))
    end

    it 'finds by originated on narrative' do
      get advanced_search_items_path(originated_on_narrative: 'bilbynarr')

      expect(response.body).to include(item_link(item))
    end

    it 'finds by admin comment' do
      get advanced_search_items_path(admin_comment: 'bilbycomment')

      expect(response.body).to include(item_link(item))
    end
  end

  it 'finds items by the sample rate, frames per second and channels of their files' do
    item = create(:item, collection:)
    create(:video_essence, item:)
    item.reload.reindex(refresh: true)
    other = create(:item, :reindex, collection:)

    { samplerate: 44_000, framesPerSecond: 24, channels: 2 }.each do |field, value|
      get advanced_search_items_path(field => value)

      expect(response.body).to include(item_link(item))
      expect(response.body).not_to include(item_link(other))
    end

    get advanced_search_items_path(samplerate: '44.1k')
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(item_link(item))
  end

  it 'finds an item by a file value corrected later' do
    item = create(:item, collection:)
    essence = create(:video_essence, item:)
    item.reload.reindex(refresh: true)

    perform_enqueued_jobs { essence.update!(samplerate: 48_000) }
    Item.search_index.refresh

    get advanced_search_items_path(samplerate: 48_000)
    expect(response.body).to include(item_link(item))
  end

  describe 'text boxes' do
    let!(:both) { create(:item, :reindex, collection:, description: 'A kava ceremony in the village') }
    let!(:one) { create(:item, :reindex, collection:, description: 'Drinking kava at night') }

    it 'needs every word of a multi-word value' do
      get advanced_search_items_path(description: 'kava ceremony')

      expect(response.body).to include(item_link(both))
      expect(response.body).not_to include(item_link(one))
    end

    it 'does not match a misspelt word' do
      get advanced_search_items_path(description: 'kavva')

      expect(response.body).not_to include(item_link(one), item_link(both))
    end

    it 'matches a quoted phrase' do
      get advanced_search_items_path(description: '"kava at night"')

      expect(response.body).to include(item_link(one))
      expect(response.body).not_to include(item_link(both))
    end
  end
end
