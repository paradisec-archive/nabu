require 'rails_helper'

describe 'Nabu access', type: :request do
  let(:oni_url) { Rails.application.config.oni_url }
  let(:open_access) { AccessCondition.new({ name: 'Open (subject to agreeing to PDSC access conditions)' }) }
  let(:collection) { create(:collection, identifier: 'AA1') }
  let(:item) { create(:item, collection:, identifier: '001', access_condition: open_access) }
  let(:essence) { create(:sound_essence, item:) }
  let(:oni_item_page) { "#{oni_url}/object?id=#{URI.encode_www_form_component('http://catalog.paradisec.org.au/repository/AA1/001')}" }

  let(:users) do
    {
      'Oni-only' => -> { create(:user) },
      'collector with no grant' => -> { create(:user).tap { |user| collection.update!(collector: user, operator: user) } },
      'read grant' => -> { create(:user).tap { |user| Permission.create!(grantable: collection, user:, level: :read) } },
      'edit grant' => -> { create(:user).tap { |user| Permission.create!(grantable: collection, user:, level: :edit) } },
      'admin' => -> { create(:admin_user) }
    }
  end

  def graphql_message
    post '/graphql', params: { query: '{ __typename }' }
    response.parsed_body.dig('errors', 0, 'message')
  end

  describe 'as a guest' do
    it 'sends Nabu pages to sign in' do
      get root_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it 'refuses GraphQL' do
      expect(graphql_message).to eq('Must be logged in to query Nabu')
    end

    it 'serves the Oni API' do
      get '/api/v1/oni/entities'
      expect(response).to have_http_status(:ok)
    end

    it 'serves the collection map feeds but not the collection page' do
      get collections_path(format: :geo_json)
      expect(response).to have_http_status(:ok)
      get collection_path(collection, format: :geo_json)
      expect(response).to have_http_status(:ok)
      get collection_path(collection)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  ['Oni-only', 'collector with no grant'].each do |kind|
    describe "as an #{kind} user" do
      before { sign_in users.fetch(kind).call }

      it 'redirects the dashboard to Oni' do
        get root_path
        expect(response).to redirect_to(oni_url)
      end

      it 'redirects search and advanced search to Oni' do
        get search_items_path
        expect(response).to redirect_to(oni_url)
        get advanced_search_items_path
        expect(response).to redirect_to(oni_url)
      end

      it 'redirects an item page to the matching Oni page' do
        get collection_item_path(collection, item)
        expect(response).to redirect_to(oni_item_page)
      end

      it 'redirects an essence download to the matching Oni item page' do
        get download_collection_item_essence_path(collection, item, essence)
        expect(response).to redirect_to(oni_item_page)
      end

      it 'sends the duplicate item form to the collection on Oni' do
        get new_collection_item_path(collection, id: item.id)
        expect(response.location).to include('/collection?id=')
      end

      it 'refuses JSON requests' do
        get users_path, params: { q: 'a' }, as: :json
        expect(response).to have_http_status(:forbidden)
      end

      it 'redirects the downloads report to Oni' do
        post send_report_items_path
        expect(response).to redirect_to(oni_url)
      end

      it 'refuses GraphQL' do
        expect(graphql_message).to eq('Nabu access requires a grant')
      end

      it 'serves the Oni API' do
        get '/api/v1/oni/entities'
        expect(response).to have_http_status(:ok)
      end

      it 'serves the collection map feed' do
        get collection_path(collection, format: :geo_json)
        expect(response).to have_http_status(:ok)
      end

      it 'leaves the terms, account and public pages open' do
        [terms_path, edit_user_registration_path, contact_path, glossary_path].each do |path|
          get path
          expect(response).to have_http_status(:ok), path
        end
      end
    end
  end

  ['read grant', 'edit grant', 'admin'].each do |kind|
    describe "as a #{kind} user" do
      before { sign_in users.fetch(kind).call }

      it 'shows the dashboard' do
        get root_path
        expect(response).to have_http_status(:ok)
      end

      it 'shows an item page' do
        get collection_item_path(collection, item)
        expect(response).to have_http_status(:ok)
      end

      it 'downloads an essence' do
        expect { get download_collection_item_essence_path(collection, item, essence) }.to change(Download, :count).by(1)
      end

      it 'shows search and advanced search' do
        get search_items_path
        expect(response).to have_http_status(:ok)
        get advanced_search_items_path
        expect(response).to have_http_status(:ok)
      end

      it 'sends the downloads report' do
        post send_report_items_path
        expect(response).to redirect_to(report_sent_items_path)
      end

      it 'accepts GraphQL' do
        expect(graphql_message).to be_nil
      end
    end
  end

  describe 'signing in' do
    def sign_in_with(user)
      post user_session_path, params: { user: { email: user.email, password: 'password' } }
    end

    it 'lands an Oni-only user on Oni' do
      sign_in_with(create(:user))
      follow_redirect!
      expect(response).to redirect_to(oni_url)
    end

    it 'lands a grant holder on the dashboard' do
      sign_in_with(create(:user, :with_grant))
      expect(response).to redirect_to(root_path)
    end

    it 'refuses a contact even with an email and password' do
      contact = create(:user, :contact_only, email: 'contact@example.com', password: 'password', password_confirmation: 'password')
      sign_in_with(contact)
      expect(response).to redirect_to(new_user_session_path)

      get root_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it 'ignores an existing access token held by a contact' do
      contact = create(:user, :contact_only, email: 'contact@example.com', password: 'password', password_confirmation: 'password')
      token = create(:user_public_token, resource_owner_id: contact.id)

      post '/graphql', params: { query: '{ __typename }' }, headers: { 'Authorization' => "Bearer #{token.token}" }

      expect(response.parsed_body.dig('errors', 0, 'message')).to eq('Must be logged in to query Nabu')
    end

    it 'sends an Oni-only user who has not accepted the terms to the terms page first' do
      sign_in create(:user, terms_accepted_at: nil)
      get root_path
      expect(response).to redirect_to(terms_path)
    end
  end

  describe 'deleting an item' do
    it 'is refused to an edit grant holder' do
      sign_in users.fetch('edit grant').call
      delete collection_item_path(collection, item)
      expect(Item.exists?(item.id)).to be(true)
    end
  end

  describe 'RO-Crates and the deposit form' do
    it 'gives a read grant holder the public RO-Crate only' do
      sign_in users.fetch('read grant').call
      get public_ro_crate_collection_item_path(collection, item)
      expect(response).to have_http_status(:ok)
      get private_ro_crate_collection_item_path(collection, item)
      expect(response).to redirect_to(root_url)
    end

    it 'refuses an item edit grant holder the private RO-Crate' do
      user = create(:user)
      Permission.create!(grantable: item, user:, level: :edit)
      sign_in user
      get private_ro_crate_collection_item_path(collection, item)
      expect(response).to redirect_to(root_url)
    end

    it 'refuses a collection grant holder the deposit form' do
      sign_in users.fetch('edit grant').call
      get deposit_form_collection_path(collection)
      expect(response).to redirect_to(root_url)
    end
  end

  describe 'commenting' do
    it 'needs read access to the item' do
      private_collection = create(:collection, private: true)
      hidden = create(:item, collection: private_collection, private: false)
      sign_in create(:user, :with_grant)

      expect do
        post comments_path, params: { commentable_type: 'Item', commentable_id: hidden.id, comment: { body: 'hi' } }
      end.not_to change(Comment, :count)
    end
  end
end
