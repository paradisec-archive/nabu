require 'rails_helper'

describe 'Oni search on staff-only fields', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:collection) do
    create(:collection, private: false, orthographic_notes: 'Uses the bilabial trill', comments: 'Deposit chased in wombatcomment echidnamedia')
  end

  before do
    create(:item, :reindex, collection:, private: false, title: 'Morning songs', ingest_notes: 'Reel quokkanote echidnamedia was damaged',
                            tracking: 'Shelf numbattrack echidnamedia', original_media: 'Cassette echidnamedia')
    collection.reindex(refresh: true)
  end

  def entities
    response.parsed_body['entities']
  end

  def highlighted_fields
    entities.flat_map { |entity| entity.dig('searchExtra', 'highlight')&.keys || [] }
  end

  %w[quokkanote numbattrack wombatcomment].each do |word|
    it "does not find a record by a word only in a staff-only field (#{word})" do
      post search_path, params: { query: word }

      expect(entities).to be_empty
    end

    it "does not find a record by an unfielded advanced search term only in a staff-only field (#{word})" do
      post search_path, params: { searchType: 'advanced', query: word }

      expect(entities).to be_empty
    end
  end

  it 'never highlights a staff-only field, even for an admin' do
    sign_in create(:admin_user)

    post search_path, params: { query: 'quokkanote' }
    expect(entities).to be_empty

    post search_path, params: { query: 'echidnamedia' }
    expect(highlighted_fields).to include('original_media')
    expect(highlighted_fields).not_to include('ingest_notes', 'tracking', 'comments')
  end

  it 'still finds and highlights a record by its other fields' do
    post search_path, params: { query: 'echidnamedia' }
    expect(entities.pluck('name')).to contain_exactly('Morning songs')
    expect(highlighted_fields).to include('original_media')

    post search_path, params: { query: 'bilabial' }
    expect(entities.pluck('name')).to contain_exactly(collection.title)
  end
end
