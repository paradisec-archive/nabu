require 'rails_helper'

describe 'Oni collector and countries', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:vanuatu) { create(:country, name: 'Vanuatu', code: 'VU') }
  let(:fiji) { create(:country, name: 'Fiji', code: 'FJ') }
  let(:nick) { create(:user, first_name: 'Nick', last_name: 'Thieberger') }
  let(:linda) { create(:user, first_name: 'Linda', last_name: 'Barwick') }

  def search(entity_type)
    post search_path, params: { query: '', filters: { entity_type: [entity_type] } }, as: :json
    response.parsed_body
  end

  def hit(entity_type) = search(entity_type)['entities'].first

  it 'gives a collection hit its collector and its countries in name order' do
    create(:collection, :reindex, collector: nick, countries: [vanuatu, fiji])

    expect(hit('Collection')).to include('collector' => ['Nick Thieberger'], 'countries' => %w[Fiji Vanuatu])
  end

  it "gives an item hit its own collector and countries, not its collection's" do
    collection = create(:collection, collector: nick, countries: [fiji])
    create(:item, :reindex, collection:, collector: linda, countries: [vanuatu])

    expect(hit('Item')).to include('collector' => ['Linda Barwick'], 'countries' => ['Vanuatu'])
  end

  # Oni shows a label for any present field, so an empty list would render "Country:" with nothing after it.
  it 'leaves countries off a collection that has none' do
    create(:collection, :reindex, collector: nick)

    expect(hit('Collection')).not_to have_key('countries')
  end

  it 'leaves collector and countries off file hits' do
    item = create(:item, collector: linda, countries: [vanuatu])
    create(:sound_essence, :reindex, item:)

    expect(hit('Essence').keys).not_to include('collector', 'countries')
  end

  it 'uses the same values as the Collector and Country facets' do
    create(:item, :reindex, collector: linda, countries: [vanuatu])

    body = search('Item')
    expect(body.dig('facets', 'collector_name').pluck('name')).to eq(body['entities'].first['collector'])
    expect(body.dig('facets', 'countries').pluck('name')).to eq(body['entities'].first['countries'])
  end

  context 'with a page of collections and items' do
    before do
      collection = create(:collection, :reindex, collector: nick, countries: [fiji])
      3.times { |n| create(:item, :reindex, collection:, identifier: "I#{n}", collector: create(:user), countries: [vanuatu]) }
      create(:collection, :reindex, identifier: 'OTHER', collector: linda, countries: [vanuatu])
    end

    {
      'search' => -> { post search_path, params: { query: '' }, as: :json },
      'entities list' => -> { get '/api/v1/oni/entities' }
    }.each do |endpoint, request|
      # One batched query per model (Collection, Item); per-row loading would make these ~5.
      it "loads the #{endpoint} without a users or countries query per entity" do
        counts = { users: 0, countries: 0 }
        counter = lambda do |*, payload|
          counts.each_key { |table| counts[table] += 1 if payload[:sql].match?(/FROM ["`]#{table}["`]/) }
        end
        ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { instance_exec(&request) }

        expect(response.parsed_body['entities'].size).to eq(5)
        expect(counts).to include(users: be <= 2, countries: be <= 2)
      end
    end
  end
end
