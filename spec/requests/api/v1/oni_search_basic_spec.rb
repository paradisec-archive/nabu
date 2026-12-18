require 'rails_helper'

describe 'Oni basic search', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }

  def names
    response.parsed_body['entities'].pluck('name')
  end

  def error_message
    response.parsed_body.dig('error', 'message')
  end

  describe 'word matching' do
    before do
      create(:collection, :reindex, title: 'Kurrama songs', description: 'Recorded in Roebourne')
      create(:collection, :reindex, title: 'Kurrama stories', description: 'Recorded in Karratha')
      create(:collection, :reindex, title: 'Yindjibarndi songs', description: 'Recorded in Roebourne')
      create(:collection, :reindex, title: 'Songs and stories', description: 'Recorded in Broome')
    end

    it 'returns only records containing every word, across fields and in any order' do
      post search_path, params: { query: 'roebourne KURRAMA' }

      expect(response).to have_http_status(:ok)
      expect(names).to contain_exactly('Kurrama songs')
    end

    it 'treats AND, OR and NOT as ordinary words' do
      post search_path, params: { query: 'songs AND stories' }

      expect(names).to contain_exactly('Songs and stories')
    end

    it 'does not fuzzy match a misspelt word' do
      post search_path, params: { query: 'kurama' }

      expect(names).to be_empty
    end

    it 'finds other English forms of a word' do
      post search_path, params: { query: 'song' }

      expect(names).to contain_exactly('Kurrama songs', 'Yindjibarndi songs', 'Songs and stories')
    end

    it 'ignores accents' do
      create(:collection, :reindex, title: 'Wāru stories', description: 'Recorded in Ngārluma country')

      post search_path, params: { query: 'waru ngarluma' }

      expect(names).to contain_exactly('Wāru stories')
    end

    it 'matches a double-quoted phrase only when its words are together and in order' do
      post search_path, params: { query: '"songs and stories"' }
      expect(names).to contain_exactly('Songs and stories')

      post search_path, params: { query: '"stories and songs"' }
      expect(names).to be_empty
    end

    it 'ignores a double quote with no closing partner' do
      post search_path, params: { query: 'kurrama "songs' }

      expect(response).to have_http_status(:ok)
      expect(names).to contain_exactly('Kurrama songs')
    end

    it 'treats * as text rather than match-all' do
      post search_path, params: { query: '*' }

      expect(response).to have_http_status(:ok)
      expect(names).not_to include('Kurrama songs')
    end
  end

  describe 'highlights' do
    it 'shows each matching text once' do
      sori = create(:language, name: 'Sori-Harengan', code: 'sbh')
      collection = create(:collection, title: 'Manus recordings', description: 'Songs', languages: [sori])
      create(:item, :reindex, collection:, title: 'Garamut of Sori', description: 'A Sori story', region: 'Sori Island',
                              content_languages: [sori], subject_languages: [sori])

      post search_path, params: { query: 'sori' }

      shown = response.parsed_body['entities'].find { |e| e['name'] == 'Garamut of Sori' }.dig('searchExtra', 'highlight').values.flatten
      expect(shown).to contain_exactly(
        'Garamut of <mark class="font-bold">Sori</mark>',
        'A <mark class="font-bold">Sori</mark> story',
        '<mark class="font-bold">Sori</mark> Island',
        '<mark class="font-bold">Sori</mark>-Harengan (sbh) · ISO 639-3'
      )
    end
  end

  describe 'what a typed word matches' do
    it 'finds a collection by its title, but not the items and files in it' do
      collection = create(:collection, :reindex, title: 'Kava songs')
      item = create(:item, :reindex, collection:, title: 'Recording one')
      create(:essence, :reindex, item:, filename: 'take.wav', mimetype: 'audio/x-wav', size: 16)

      post search_path, params: { query: 'kava' }

      expect(names).to contain_exactly('Kava songs')
    end

    it 'does not find records by record type, file type, access condition, country code or operator' do
      operator = create(:user, first_name: 'Zebedee', last_name: 'Quollson')
      item = create(:item, title: 'Recording one', description: 'Songs at dusk', operator:, access_condition: create(:access_condition, name: 'Open'),
                           countries: [create(:country, code: 'PG', name: 'Papua New Guinea')])
      create(:essence, :reindex, item:, filename: 'scan.dat', mimetype: 'application/pdf', size: 16)
      item.reload.reindex(refresh: true)

      %w[item essence pdf open PG quollson].each do |word|
        post search_path, params: { query: word }
        expect(names).to be_empty, "#{word} found #{names.inspect}"
      end

      post search_path, params: { query: 'papua' }
      expect(names).to include('Recording one')
    end

    it 'does not find a collection by its media, tape location or metadata source' do
      create(:collection, :reindex, title: 'Paperwork', media: 'Reels wombatmedia', tape_location: 'Shelf wombatshelf',
                                    metadata_source: 'Card wombatcard')

      %w[wombatmedia wombatshelf wombatcard].each do |word|
        post search_path, params: { query: word }
        expect(names).to be_empty, "#{word} found #{names.inspect}"
      end
    end
  end

  describe 'identifier matches' do
    let!(:collection) { create(:collection, identifier: 'BB1', title: 'Bilinarra recordings') }

    before do
      %w[001 002 003].each { |identifier| create(:item, collection:, identifier:, title: "Bilinarra session #{identifier}") }
      # A large Item index, as in production, gives the identifier a high IDF there too.
      other = create(:collection, identifier: 'BB2', title: 'Other recordings')
      create_list(:item, 100, collection: other, title: 'Unrelated session') # rubocop:disable FactoryBot/ExcessiveCreateList
      Collection.reindex
      Item.reindex
    end

    it 'ranks the collection whose identifier is the query above its items' do
      post search_path, params: { query: 'bb1' }

      expect(names.first).to eq('Bilinarra recordings')
      expect(names).to include('Bilinarra session 001', 'Bilinarra session 002', 'Bilinarra session 003')
    end

    it 'ranks the item whose full identifier is the query first' do
      post search_path, params: { query: 'BB1-002' }

      expect(names.first).to eq('Bilinarra session 002')
    end
  end

  describe 'empty queries' do
    before do
      create(:collection, :reindex, title: 'Public collection')
      create(:collection, :reindex, title: 'Private collection', private: true)
    end

    ['', '   '].each do |blank|
      it "returns every visible record for #{blank.inspect}" do
        post search_path, params: { query: blank }

        expect(response).to have_http_status(:ok)
        expect(names).to contain_exactly('Public collection')
      end
    end
  end

  describe 'limit 0' do
    before do
      create(:collection, :reindex, title: 'First')
      create(:collection, :reindex, title: 'Second')
    end

    it 'returns no entities but the usual total and facets' do
      post search_path, params: { query: '', limit: 0 }, as: :json

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['entities']).to eq([])
      expect(body['total']).to eq(2)
      expect(body.dig('facets', 'entity_type')).to contain_exactly({ 'name' => 'http://pcdm.org/models#Collection', 'label' => 'Collection', 'count' => 2 })
      expect(body['incompleteFacets']).to eq([])
    end
  end

  describe 'bounding box rules' do
    it 'rejects geohashPrecision without a boundingBox' do
      post search_path, params: { query: '', geohashPrecision: 3 }, as: :json

      expect(response).to have_http_status(:bad_request)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      expect(error_message).to include('boundingBox')
      expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'geohashPrecision'))
    end

    it 'rejects a box whose bottomLeft latitude is above its topRight latitude' do
      bounding_box = { topRight: { lat: -10, lng: 130 }, bottomLeft: { lat: 10, lng: 120 } }
      post search_path, params: { query: '', boundingBox: bounding_box }, as: :json

      expect(response).to have_http_status(:bad_request)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      expect(error_message).to include('bottomLeft.lat')
      expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'boundingBox'))
    end

    context 'when the box crosses the antimeridian' do
      def point(lng)
        { north_limit: -17, south_limit: -18, west_limit: lng - 0.5, east_limit: lng + 0.5 }
      end

      before do
        collection = create(:collection, :reindex, title: 'Pacific', **point(0))
        create(:item, :reindex, collection:, title: 'East of the line', **point(179))
        create(:item, :reindex, collection:, title: 'West of the line', **point(-179))
        create(:item, :reindex, collection:, title: 'Greenwich', **point(0))
        create(:item, :reindex, collection:, title: 'Straddling the line', north_limit: -17, south_limit: -18, west_limit: 178, east_limit: -176)
      end

      it 'returns records on both sides of 180 degrees and none elsewhere' do
        bounding_box = { topRight: { lat: -10, lng: -170 }, bottomLeft: { lat: -20, lng: 170 } }
        post search_path, params: { query: '', boundingBox: bounding_box }, as: :json

        expect(response).to have_http_status(:ok)
        expect(names).to contain_exactly('East of the line', 'West of the line', 'Straddling the line')
      end
    end
  end
end
