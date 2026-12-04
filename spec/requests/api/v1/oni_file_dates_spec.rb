require 'rails_helper'

describe 'Oni file dates', :no_catalog_upload, type: :request do
  let(:collection) { create(:collection) }
  let(:item) { create(:item, collection:, originated_on: Date.new(1965, 3, 1)) }
  let(:other_item) { create(:item, collection:, originated_on: Date.new(1970, 1, 1)) }
  let!(:file) { create(:essence, item:, size: 1_234) }
  let!(:other_file) { create(:essence, item: other_item, size: 1_234) }

  def entity_ids = response.parsed_body['entities'].pluck('id')
  def file_url(essence) = repository_essence_url(collection, essence.item, essence.filename)

  it "sorts files on /entities by their item's corrected date" do
    item.update!(originated_on: Date.new(1972, 3, 1))

    get '/api/v1/oni/entities', params: { entityType: 'http://schema.org/MediaObject', sort: 'originatedOn' }

    expect(entity_ids).to eq([file_url(other_file), file_url(file)])
  end

  describe '/search', :search do
    include ActiveJob::TestHelper

    before do
      perform_enqueued_jobs { item.update!(originated_on: Date.new(1972, 3, 1)) }
      Essence.search_index.refresh
    end

    it "sorts files by their item's corrected date" do
      post '/api/v1/oni/search', params: { query: '', filters: { entity_type: ['Essence'] }, sort: 'originatedOn' }

      expect(entity_ids).to eq([file_url(other_file), file_url(file)])
    end

    it "filters files by their item's corrected date" do
      post '/api/v1/oni/search', params: {
        query: '', filters: { entity_type: ['Essence'], originatedOn: { gte: '1972-01-01', lte: '1972-12-31' } }
      }

      expect(entity_ids).to eq([file_url(file)])
    end
  end
end
