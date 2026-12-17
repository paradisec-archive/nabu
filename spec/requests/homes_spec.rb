require 'rails_helper'

describe 'home page', type: :request do
  let(:user) { create(:user, :with_grant) }

  it 'redirects to the login page when not signed in' do
    get root_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it 'shows the dashboard when signed in' do
    sign_in user
    get root_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to have_text("Dashboard for #{user.name}")
  end

  it 'lists records the user holds a grant on, not ones they are only named on' do
    granted = create(:collection, title: 'Granted collection')
    granted_item = create(:item, title: 'Granted item')
    create(:collection, title: 'Collected collection', collector: user, operator: user)
    create(:item, title: 'Collected item', collector: user)
    Permission.create!(grantable: granted, user:, level: :read)
    Permission.create!(grantable: granted_item, user:, level: :read)

    sign_in user
    get root_path

    expect(response.body).to include('Granted collection', 'Granted item')
    expect(response.body).not_to include('Collected collection', 'Collected item')
  end

  it 'shows an admin the records they are named on' do
    admin = create(:admin_user)
    create(:collection, title: 'Admin collected', collector: admin)

    sign_in admin
    get root_path

    expect(response.body).to include('Admin collected')
  end
end
