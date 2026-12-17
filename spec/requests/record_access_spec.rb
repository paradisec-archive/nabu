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
end
