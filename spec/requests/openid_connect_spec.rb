require 'rails_helper'

describe 'OpenID Connect', type: :request do
  describe 'GET /oauth/userinfo' do
    let(:user) { create(:user, first_name: 'Ada', last_name: 'Lovelace') }
    let(:application) { create(:oauth_application, scopes: 'openid profile') }
    let(:token) { create(:oauth_access_token, application:, resource_owner_id: user.id, scopes: 'openid profile') }

    it 'returns the first name as given_name and the last name as family_name' do
      get '/oauth/userinfo', headers: { 'Authorization' => "Bearer #{token.token}" }

      expect(response.parsed_body).to include('given_name' => 'Ada', 'family_name' => 'Lovelace')
    end
  end
end
