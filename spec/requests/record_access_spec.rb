require 'rails_helper'

describe 'Record access', :no_catalog_upload, type: :request do
  let(:open_access) { AccessCondition.new({ name: 'Open (subject to agreeing to PDSC access conditions)' }) }

  describe 'Oni files on a private item' do
    let(:collection) { create(:collection) }
    let(:item) { create(:item, collection:, private: true, access_condition: open_access) }
    let!(:essence) { create(:essence, item:, size: 1_234) }

    before { sign_in create(:user) }

    it 'leaves them out of the files list' do
      get '/api/v1/oni/files'
      expect(response.parsed_body['files'].pluck('filename')).not_to include(essence.filename)
    end

    it 'refuses the file' do
      id = URI.encode_www_form_component(repository_essence_url(collection, item, essence.filename))
      get "/api/v1/oni/file/#{id}", params: { noRedirect: 'true' }
      expect(response.parsed_body).not_to have_key('location')
    end
  end

  describe 'the GeoJSON feed of a public collection' do
    let(:collection) { create(:collection, private: false) }

    it 'leaves out private items' do
      create(:item, collection:, title: 'Visible item', private: false)
      create(:item, collection:, title: 'Hidden item', private: true)

      get collection_path(collection, format: :geo_json)

      expect(response.body).to include('Visible item')
      expect(response.body).not_to include('Hidden item')
    end
  end

  describe 'undoing a change' do
    let(:editor) { create(:user, :with_grant) }
    let(:collection) { create(:collection) }
    let(:item) { create(:item, collection:, private: false) }
    let!(:grant) { Permission.create!(grantable: item, user: editor, level: :edit) }

    def edit_as(user, **attributes)
      PaperTrail.request(whodunnit: user.id.to_s) { item.update!(**attributes) }
      item.versions.last
    end

    before { sign_in editor }

    it 'is refused once the editor has lost their grant' do
      version = edit_as(editor, title: 'Edited title')
      grant.destroy!

      post revert_version_path(version)

      expect(item.reload.title).to eq('Edited title')
    end

    it 'never brings back a deleted item' do
      version = edit_as(editor, title: 'Edited title')
      item.destroy!

      post revert_version_path(version)

      expect(Item.exists?(item.id)).to be(false)
    end

    it 'never changes what only admins may set' do
      version = edit_as(editor, title: 'Edited title')
      item.update!(private: true)

      post revert_version_path(version)

      expect(item.reload).to have_attributes(title: 'Title of item', private: true)
    end
  end

  describe 'duplicating an item' do
    let(:editor) { create(:user) }
    let(:collection) { create(:collection) }
    let(:other_item) { create(:item, private: true, admin_comment: 'Staff only note') }

    before do
      Permission.create!(grantable: collection, user: editor, level: :edit)
      sign_in editor
    end

    it 'refuses an item the user cannot edit' do
      get new_collection_item_path(collection, id: other_item.id)
      expect(response.body).not_to include('Staff only note')
    end
  end

  describe 'editing an item' do
    let(:editor) { create(:user) }
    let(:collection) { create(:collection) }
    let(:item) { create(:item, collection:, identifier: '001') }
    let(:elsewhere) { create(:collection) }

    before do
      Permission.create!(grantable: item, user: editor, level: :edit)
      sign_in editor
    end

    it 'keeps its collection and identifier' do
      patch collection_item_path(collection, item), params: { item: { collection_id: elsewhere.id, identifier: '999', title: 'New title' } }

      expect(item.reload).to have_attributes(collection_id: collection.id, identifier: '001', title: 'New title')
    end
  end

  describe 'looking up a user by unikey' do
    before { create(:user, unikey: 'abcd1234', email: 'person@example.com') }

    def look_up
      post '/graphql', params: { query: '{ userByUnikey(unikey: "abcd1234") { email } }' }
      response.parsed_body.dig('data', 'userByUnikey')
    end

    it 'is refused to a grant holder' do
      sign_in create(:user, :with_grant)
      expect(look_up).to be_nil
    end

    it 'works for an admin' do
      sign_in create(:admin_user)
      expect(look_up).to eq('email' => 'person@example.com')
    end
  end

  describe 'items reached through GraphQL' do
    let(:viewer) { create(:user) }
    let(:collection) { create(:collection, private: false) }
    let(:visible) { create(:item, collection:, private: false, access_condition: open_access) }

    before do
      create(:item, collection: create(:collection, private: true), title: 'Hidden item', private: true, access_condition: visible.access_condition)
      Permission.create!(grantable: visible, user: viewer, level: :read)
      sign_in viewer
    end

    it 'leaves out private items in nested lists' do
      query = "{ item(fullIdentifier: \"#{visible.full_identifier}\") { access_condition { items { title } } } }"
      post '/graphql', params: { query: }

      expect(response.parsed_body.dig('data', 'item', 'access_condition', 'items')).to eq([{ 'title' => visible.title }])
    end

    it 'leaves out private collections in nested lists' do
      create(:collection, private: true, access_condition: visible.access_condition, title: 'Hidden collection')
      collection.update!(access_condition: visible.access_condition)

      query = "{ item(fullIdentifier: \"#{visible.full_identifier}\") { access_condition { collections { title } } } }"
      post '/graphql', params: { query: }

      expect(response.parsed_body.dig('data', 'item', 'access_condition', 'collections')).to eq([{ 'title' => collection.title }])
    end
  end

  describe 'GraphQL item search', :search do
    it 'still returns readable items' do
      collection = create(:collection, :reindex, private: false)
      item = create(:item, :reindex, collection:, private: false)
      Item.search_index.refresh
      sign_in create(:user, :with_grant)

      post '/graphql', params: { query: '{ items { total results { full_identifier } } }' }

      expect(response.parsed_body['errors']).to be_nil
      expect(response.parsed_body.dig('data', 'items', 'results')).to include({ 'full_identifier' => item.full_identifier })
    end
  end

  describe 'editing a collection' do
    let(:collection) { create(:collection, identifier: 'KEEP1') }

    it 'keeps its identifier for a non-admin editor' do
      editor = create(:user)
      Permission.create!(grantable: collection, user: editor, level: :edit)
      sign_in editor

      patch collection_path(collection), params: { collection: { identifier: 'MOVED1', title: 'New title' } }

      expect(collection.reload).to have_attributes(identifier: 'KEEP1', title: 'New title')
    end
  end

  describe 'GraphQL from a browser session' do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it 'needs a CSRF token' do
      sign_in create(:admin_user)

      post '/graphql', params: { query: '{ __typename }' }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'needs one even when a token is also sent' do
      sign_in create(:admin_user)
      token = create(:user_public_token, resource_owner_id: create(:user, :with_grant).id)

      post '/graphql', params: { query: '{ __typename }', access_token: token.token }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'still accepts a bearer token without one' do
      token = create(:admin_user_public_token, resource_owner_id: create(:admin_user).id)

      post '/graphql', params: { query: '{ __typename }' }, headers: { 'Authorization' => "Bearer #{token.token}" }

      expect(response.parsed_body.dig('data', '__typename')).to eq('Query')
    end
  end
end
