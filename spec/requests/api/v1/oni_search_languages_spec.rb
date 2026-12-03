require 'rails_helper'

describe 'Oni search language facet', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }
  let(:collection) { create(:collection, :reindex) }
  let(:iso) { create(:language, name: 'Warlpiri', code: 'wbp') }
  let(:glottolog) { create(:language, :glottolog, name: 'Warlpiri', code: 'warl1254') }
  let(:dialect) { create(:language, :glottolog_dialect, name: 'Ngaliya', code: 'ngal1292') }
  let(:austlang) { create(:language, :austlang, name: 'Warlpiri', code: 'C15') }

  def language_buckets
    response.parsed_body.dig('facets', 'languages_with_code').to_h { |bucket| [bucket['name'], bucket.except('name')] }
  end

  def item_identifiers
    response.parsed_body['entities'].filter_map { |entity| entity.dig('identifiers', 'itemIdentifier') }
  end

  before do
    create(:item, :reindex, collection:, identifier: 'ISO', content_languages: [iso])
    create(:item, :reindex, collection:, identifier: 'GLOTTOLOG', content_languages: [glottolog])
    create(:item, :reindex, collection:, identifier: 'DIALECT', content_languages: [dialect])
    create(:item, :reindex, collection:, identifier: 'AUSTLANG', content_languages: [austlang])
  end

  it 'names each bucket by Source and Code, labels it with the Language, and counts records' do
    create(:item, :reindex, collection:, identifier: 'BOTH', content_languages: [iso, glottolog])

    post search_path, params: { query: '', filters: { entity_type: ['Item'] } }

    expect(language_buckets).to eq(
      'glottolog:warl1254' => { 'label' => 'Warlpiri (warl1254) · Glottolog', 'count' => 2 },
      'iso639-3:wbp' => { 'label' => 'Warlpiri (wbp) · ISO 639-3', 'count' => 2 },
      'austlang:C15' => { 'label' => 'Warlpiri (C15) · AUSTLANG', 'count' => 1 },
      'glottolog:ngal1292' => { 'label' => 'Ngaliya (ngal1292) · Glottolog dialect', 'count' => 1 }
    )
    expect(language_buckets.keys.first(2)).to eq(%w[glottolog:warl1254 iso639-3:wbp])
    expect_valid_against_schema(response.parsed_body['facets'], "#{RoCrateApiSchema::SEARCH_RESPONSE}/properties/facets")
  end

  it 'counts a collection once however many of its items share a Language' do
    create(:item, :reindex, collection:, identifier: 'ISO2', content_languages: [iso])
    collection.reload.reindex(refresh: true)

    post search_path, params: { query: '', filters: { entity_type: ['Collection'] } }

    expect(language_buckets['iso639-3:wbp']).to eq('label' => 'Warlpiri (wbp) · ISO 639-3', 'count' => 1)
  end

  it 'returns only items tagged with the Language whose bucket is chosen' do
    post search_path, params: { query: '', filters: { languages_with_code: ['glottolog:warl1254'] } }

    expect(item_identifiers).to contain_exactly('GLOTTOLOG')
  end

  it 'returns up to 10,000 buckets when facetSize asks for the maximum' do
    Language.insert_all!(Array.new(10_001) { |n| { source: 'glottolog', code: format('m%03d%04d', n / 10_000, n % 10_000), name: "Many #{n}" } })
    many = Language.where('code LIKE ?', 'm00%').pluck(:id)
    # Split across items: OpenSearch caps a document at 10,000 nested objects.
    many.each_slice(5_001).with_index do |language_ids, n|
      item = create(:item, collection:, identifier: "MANY#{n}", content_languages: [iso])
      ItemContentLanguage.insert_all!(language_ids.map { |language_id| { item_id: item.id, language_id: } })
      item.reload.reindex(refresh: true)
    end

    post search_path, params: { query: '', filters: { entity_type: ['Item'] }, facetSize: { languages_with_code: 10_000 } }, as: :json

    expect(language_buckets.size).to eq(10_000)
    expect(response.parsed_body['incompleteFacets']).to eq(['languages_with_code'])
  end
end
