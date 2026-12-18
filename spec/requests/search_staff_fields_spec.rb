require 'rails_helper'

describe 'Nabu search on staff-only fields', :no_catalog_upload, :search, type: :request do
  let(:collection) { create(:collection, :reindex, private: false, comments: 'Deposit chased in wombatcomment') }
  let!(:item) do
    create(:item, :reindex, collection:, private: false, ingest_notes: 'Reel quokkanote was damaged', tracking: 'Shelf numbattrack',
                            admin_comment: 'Check bilbycomment later', original_media: 'Cassette echidnamedia')
  end

  let(:item_link) { %(href="#{collection_item_path(collection, item)}") }
  let(:collection_link) { %(href="#{collection_path(collection)}") }

  shared_examples 'basic search without staff-only fields' do
    it 'does not find an item by its ingest notes, tracking or admin comment' do
      %w[quokkanote numbattrack bilbycomment].each do |word|
        get search_items_path(search: word)
        expect(response.body).not_to include(item_link)
      end
    end

    it 'does not find a collection by its comments' do
      get search_collections_path(search: 'wombatcomment')

      expect(response.body).not_to include(collection_link)
    end

    it 'still finds an item by its other fields' do
      get search_items_path(search: 'echidnamedia')

      expect(response.body).to include(item_link)
    end
  end

  describe 'basic search as a user with a grant' do
    before { sign_in create(:user, :with_grant) }

    it_behaves_like 'basic search without staff-only fields'
  end

  describe 'basic search as an admin' do
    before { sign_in create(:admin_user) }

    it_behaves_like 'basic search without staff-only fields'
  end

  describe 'advanced search' do
    def staff_field_names(model)
      model.search_staff_fields.flat_map { |field| [%(name="#{field}"), %(name="#{field}_blank")] }
    end

    context 'as a user with a grant' do
      before { sign_in create(:user, :with_grant) }

      it 'shows no staff-only text boxes or blank checkboxes' do
        get advanced_search_items_path
        expect(response.body).not_to include(*staff_field_names(Item))

        get advanced_search_collections_path
        expect(response.body).not_to include(*staff_field_names(Collection))
      end

      it 'ignores staff-only parameters' do
        get advanced_search_items_path(full_identifier: item.full_identifier, ingest_notes: 'nomatch', admin_comment: 'nomatch', tracking_blank: true)
        expect(response.body).to include(item_link)

        get advanced_search_collections_path(identifier: collection.identifier, comments: 'nomatch', comments_blank: true)
        expect(response.body).to include(collection_link)
      end
    end

    context 'as an admin' do
      before { sign_in create(:admin_user) }

      it 'shows the staff-only text boxes and blank checkboxes' do
        get advanced_search_items_path
        expect(response.body).to include(*staff_field_names(Item))

        get advanced_search_collections_path
        expect(response.body).to include(*staff_field_names(Collection))
      end

      it 'searches by staff-only fields' do
        get advanced_search_items_path(full_identifier: item.full_identifier, ingest_notes: 'nomatch')
        expect(response.body).not_to include(item_link)

        get advanced_search_items_path(ingest_notes: 'quokkanote')
        expect(response.body).to include(item_link)

        get advanced_search_collections_path(comments: 'wombatcomment')
        expect(response.body).to include(collection_link)
      end
    end
  end

  describe 'GraphQL items' do
    def search_items(arguments)
      post '/graphql', params: { query: "{ items(#{arguments}) { total results { full_identifier } } }" }
      response.parsed_body
    end

    it 'refuses a staff-only argument from a user who is not an admin' do
      sign_in create(:user, :with_grant)

      body = search_items('tracking: "numbattrack"')

      expect(body['errors'].pluck('message')).to eq(['Only admins can search items by tracking'])
      expect(body.dig('data', 'items')).to be_nil
    end

    it 'still searches by staff-only arguments for an admin' do
      sign_in create(:admin_user)

      expect(search_items('ingest_notes: "quokkanote"').dig('data', 'items', 'results')).to eq([{ 'full_identifier' => item.full_identifier }])
      expect(search_items('ingest_notes: "nomatch"').dig('data', 'items', 'results')).to eq([])
    end
  end
end
