# rubocop:disable Metrics/BlockLength
Rails.application.routes.draw do
  use_doorkeeper_openid_connect
  use_doorkeeper

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get '/up' => 'rails/health#show', as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/*
  # get 'service-worker' => 'rails/pwa#service_worker', as: :pwa_service_worker
  # get 'manifest' => 'rails/pwa#manifest', as: :pwa_manifest

  get '/robots.txt' => 'robots#index', format: :text

  # Graphql
  get '/paradisec.graphql', to: 'graphql#schema', as: 'graphql_schema'
  mount GraphiQL::Rails::Engine, at: '/graphiql', graphql_path: '/graphql'
  post '/graphql', to: 'graphql#execute'

  # Admin
  ActiveAdmin.routes(self)

  # Auth
  devise_for :users, controllers: { registrations: 'registrations' }

  root to: 'page#dashboard'

  get '/terms' => 'terms#show', as: 'terms'
  post '/terms/accept' => 'terms#accept', as: 'accept_terms'

  get '/contact' => 'page#contact'
  get '/dashboard' => redirect('/')
  get '/glossary' => 'page#glossary'
  get '/apidoc' => 'page#apidoc'
  get '/tlcmap' => 'page#tlcmap'

  post 'versions/:id/revert' => 'versions#revert', :as => 'revert_version'

  get '/users' => 'users#index'
  get '/users/:id' => 'users#show'

  resources :countries, only: %i[index show]
  resources :languages, only: %i[index show]
  resources :data_categories, only: %i[index show]
  resources :data_types, only: %i[index show]
  get '/collections.:format' => 'collection_feeds#index', constraints: { format: 'geo_json' }
  get '/collections/:id.:format' => 'collection_feeds#show', constraints: { format: 'geo_json' }
  resources :collections, except: :index do
    collection do
      get 'last_search' => 'collections#return_to_last_search'
      get 'search' => 'collections#search'
      get 'advanced_search' => 'collections#advanced_search'
      get 'bulk_update' => 'collections#bulk_edit'
      patch 'bulk_update' => 'collections#bulk_update'
      get 'metadata' => 'collections#new_from_metadata'
      post 'spreadsheet' => 'collections#create_from_spreadsheet'
    end
    member do
      get :private_ro_crate
      get :public_ro_crate
      get :deposit_form
      get :essences_csv
    end
    resources :items, except: %i[index] do
      member do
        get :private_ro_crate
        get :public_ro_crate
        get :data
        patch :inherit_details
        get :essences_csv
      end
      resources :essences, only: %i[show destroy] do
        member do
          get :download
          get :display
        end
      end
      resource :annotations, only: %i[show update], controller: 'item_annotations'
    end
  end
  resources :items, only: [] do
    collection do
      get 'last_search' => 'items#return_to_last_search'
      get 'search' => 'items#search'
      get 'advanced_search' => 'items#advanced_search'
      get 'bulk_update' => 'items#bulk_edit'
      patch 'bulk_update' => 'items#bulk_update'
      get 'new_report' => 'items#new_report'
      post 'send_report' => 'items#send_report'
      get 'report_sent' => 'items#report_sent'
    end
  end

  # NOTE: This is needed to make sure we generate the URLs with the right host
  scope host: 'catalog.paradisec.org.au', port: nil do
    get '/repository/:collection_identifier' => 'repository#collection', :as => 'repository_collection'
    get '/repository/:collection_identifier/:item_identifier' => 'repository#item', :as => 'repository_item'
    get '/repository/:collection_identifier/:item_identifier/:essence_filename' => 'repository#essence',
        :as => 'repository_essence',
        :constraints => { essence_filename: /.*/ }
  end

  get '/essences/mimetypes' => 'essences#list_mimetypes', as: 'list_mimetypes'

  resources :comments, shallow: true do
    post 'approve' => 'comments#approve', :on => :member
    post 'spam'    => 'comments#spam',    :on => :member
  end
  resources :universities, only: :create

  scope '/oai', as: 'oai' do
    get 'item' => 'oai#item'
    post 'item' => 'oai#item'
    get 'collection' => 'oai#collection'
    post 'collection' => 'oai#collection'
  end

  authenticated :user, ->(user) { user.admin? } do
    mount MissionControl::Jobs::Engine, at: '/jobs'
    mount Searchjoy::Engine, at: '/searchjoy'
    match '/_dashboards/*path' => 'opensearch_dashboard#index', via: %i[get post put patch delete]
  end

  namespace :api do
    namespace :v1 do
      scope '/oni', as: 'oni', defaults: { format: :json } do
        use_doorkeeper do
          skip_controllers :authorized_applications, :applications
        end

        get 'capabilities' => 'oni#capabilities'
        get 'entities' => 'oni#entities'
        get 'entity/:id' => 'oni#entity', constraints: { id: %r{[^/]+} }
        get 'entity/:id/metadata' => 'oni#metadata', constraints: { id: %r{[^/]+} }
        get 'files' => 'oni#files'
        get 'file/:id' => 'oni#file', constraints: { id: %r{[^/]+} }
        get 'announcements' => 'oni#announcements'
        post 'search' => 'oni#search'
      end
    end
  end
end
# rubocop:enable Metrics/BlockLength
