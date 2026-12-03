require 'rails_helper'

describe Oni::CollectionUrls do
  subject(:urls) do
    described_class.new(
      collection: 'https://catalog.example/repository/(.*)',
      item: 'https://catalog.example/repository/(.*)/(.*)'
    )
  end

  it 'reads the identifier from a collection URL' do
    expect(urls.collection_identifier_from('https://catalog.example/repository/AA1')).to eq('AA1')
  end

  it 'rejects item and essence URLs as collection URLs' do
    expect(urls.collection_identifier_from('https://catalog.example/repository/AA1/001')).to be_nil
    expect(urls.collection_identifier_from('https://catalog.example/repository/AA1/001/a.wav')).to be_nil
  end

  it 'reads the collection and item identifiers from an item URL' do
    expect(urls.item_identifiers_from('https://catalog.example/repository/AA1/001')).to eq(%w[AA1 001])
  end

  it 'rejects collection and essence URLs as item URLs' do
    expect(urls.item_identifiers_from('https://catalog.example/repository/AA1')).to be_nil
    expect(urls.item_identifiers_from('https://catalog.example/repository/AA1/001/a.wav')).to be_nil
  end

  it 'rejects URLs that only contain a collection URL' do
    expect(urls.collection_identifier_from('https://evil.example/?https://catalog.example/repository/AA1')).to be_nil
  end

  it 'builds a collection URL' do
    expect(urls.collection_id('AA1')).to eq('https://catalog.example/repository/AA1')
  end

  it 'leaves an item URL unmatched as a rootCollection filter value' do
    item_url = 'https://catalog.example/repository/AA1/001'

    expect(Oni::FilterCodecs::RootCollection.indexed_value(item_url, urls)).to eq(item_url)
  end
end
