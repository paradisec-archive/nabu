require 'rails_helper'

describe 'Oni data category, data type and discourse type facets', :no_catalog_upload, :search, type: :request do
  include ActiveJob::TestHelper

  let(:search_path) { '/api/v1/oni/search' }
  let(:song) { create(:data_category, name: 'song') }
  let(:lexicon) { create(:data_category, name: 'lexicon') }
  let(:sound) { create(:data_type, name: 'Sound') }
  let(:narrative) { create(:discourse_type, name: 'narrative') }

  def search(filters = {})
    post search_path, params: { query: '', filters: }, as: :json
    response.parsed_body
  end

  def facet(body, key) = body.dig('facets', key).to_h { |value| [value['name'], value['count']] }

  context 'with a collection, its item and the item’s file' do
    before do
      item = create(:item, data_categories: [song], data_types: [sound], discourse_type: narrative)
      create(:sound_essence, item:)
      [Collection, Item, Essence].each { |model| model.reindex(refresh: true) }
    end

    it 'counts the collection, the item and the file in each facet', :aggregate_failures do
      body = search

      expect(facet(body, 'data_categories')).to eq('song' => 3)
      expect(facet(body, 'data_types')).to eq('Sound' => 3)
      expect(facet(body, 'discourse_type_name')).to eq('narrative' => 3)
    end

    it 'filters on each facet', :aggregate_failures do
      expect(search('data_categories' => ['song'])['total']).to eq(3)
      expect(search('data_types' => ['Sound'])['total']).to eq(3)
      expect(search('discourse_type_name' => ['narrative'])['total']).to eq(3)
      expect(search('data_categories' => ['lexicon'])['total']).to eq(0)
    end
  end

  describe 'keeping the collection and file documents current' do
    def indexed(record)
      record.class.search_index.refresh
      record.class.search_index.retrieve(record)
    end

    let(:item) { create(:item, :reindex, data_categories: [song]) }
    let!(:essence) { create(:sound_essence, :reindex, item:) }

    before { item.collection.reindex(refresh: true) }

    it 'reindexes them when the item’s data categories change', :aggregate_failures do
      perform_enqueued_jobs { item.update!(data_category_ids: [lexicon.id]) }

      expect(indexed(item.collection)['data_categories']).to eq(['lexicon'])
      expect(indexed(essence)['data_categories']).to eq(['lexicon'])
    end

    it 'reindexes them when the item’s discourse type changes', :aggregate_failures do
      perform_enqueued_jobs { item.update!(discourse_type: narrative) }

      expect(indexed(item.collection)['discourse_type_name']).to eq(['narrative'])
      expect(indexed(essence)['discourse_type_name']).to eq('narrative')
    end

    it 'reindexes the file when the item’s countries change' do
      perform_enqueued_jobs { item.update!(countries: [create(:country, name: 'Fiji', code: 'FJ')]) }

      expect(indexed(essence)['countries']).to eq(['Fiji'])
    end

    it 'reindexes the collection once for a bulk edit of its items', :aggregate_failures do
      other = create(:item, collection: item.collection, identifier: 'OTHER')

      expect do
        Item.batching_collection_reindex do
          item.update!(data_category_ids: [lexicon.id])
          other.update!(data_category_ids: [lexicon.id])
        end
      end.to have_enqueued_job(Searchkick::BulkReindexJob).with(hash_including(class_name: 'Collection')).exactly(:once)
    end

    it 'keeps batching through a nested batch' do
      other = create(:item, collection: item.collection, identifier: 'OTHER')

      expect do
        Item.batching_collection_reindex do
          Item.batching_collection_reindex { item.update!(data_category_ids: [lexicon.id]) }
          other.update!(data_category_ids: [lexicon.id])
        end
      end.to have_enqueued_job(Searchkick::BulkReindexJob).with(hash_including(class_name: 'Collection')).exactly(:once)
    end

    it 'drops the item’s values from the collection when the item goes' do
      essence.destroy!
      perform_enqueued_jobs { item.destroy! }

      expect(indexed(item.collection)['data_categories']).to eq([])
    end
  end
end
