require 'rails_helper'

describe 'Oni advanced search', :no_catalog_upload, :search, type: :request do
  let(:search_path) { '/api/v1/oni/search' }

  def advanced(query)
    post search_path, params: { searchType: 'advanced', query: }
  end

  def names
    response.parsed_body['entities'].map { |entity| entity['name'] }
  end

  def filenames
    response.parsed_body['entities'].filter_map { |entity| entity.dig('identifiers', 'filename') }
  end

  def pdf_content(text) = [{ type: 'page', text:, page: 3 }].to_json

  def create_file(item, filename, **) = create(:essence, :reindex, item:, filename:, size: 16, **)

  it 'combines a field group, AND and NOT' do
    create(:collection, :reindex, title: 'Alpha stories')
    create(:collection, :reindex, title: 'Beta songs')
    create(:collection, :reindex, title: 'Alpha gamma')
    create(:collection, :reindex, title: 'Delta')

    advanced('name: (alpha OR beta) AND NOT gamma')

    expect(response).to have_http_status(:ok)
    expect(names).to contain_exactly('Alpha stories', 'Beta songs')
  end

  it 'matches every word of an unquoted value in any order, but a quoted value only as a phrase' do
    create(:collection, :reindex, title: 'West Alor wordlist')
    create(:collection, :reindex, title: 'Alor and West')

    advanced('name: west alor')
    expect(names).to contain_exactly('West Alor wordlist', 'Alor and West')

    advanced('name: "West Alor"')
    expect(names).to contain_exactly('West Alor wordlist')
  end

  it 'treats a wildcard as literal text' do
    create(:collection, :reindex, title: 'Kurrama stories')

    advanced('name: kur*')

    expect(response).to have_http_status(:ok)
    expect(names).to be_empty

    advanced('name: kurrama')
    expect(names).to contain_exactly('Kurrama stories')
  end

  it 'reads lowercase operators as words' do
    create(:collection, :reindex, title: 'Salt and pepper')
    create(:collection, :reindex, title: 'Salt')

    advanced('name: salt and pepper')

    expect(names).to contain_exactly('Salt and pepper')
  end

  it 'finds a file by filename with name:' do
    item = create(:item, :reindex, title: 'Recordings')
    create_file(item, 'fieldnotes.pdf')
    create_file(item, 'other.wav')

    advanced('name: fieldnotes.pdf')

    expect(filenames).to contain_exactly('fieldnotes.pdf')
  end

  it 'searches descriptions with description:' do
    create(:collection, :reindex, title: 'C', description: 'Recorded on Bathurst island')
    create(:item, :reindex, title: 'I', description: 'An island story')
    create(:collection, :reindex, title: 'Other', description: 'Mainland')

    advanced('description: island')

    expect(names).to contain_exactly('C', 'I')
  end

  it 'searches identifiers with identifier:' do
    collection = create(:collection, :reindex, identifier: 'ZZ9', title: 'Zed')
    create(:item, :reindex, collection:, identifier: '042', title: 'Forty two')
    create(:item, :reindex, collection:, identifier: '043', title: 'Forty three')

    advanced('identifier: ZZ9-042')

    expect(names).to contain_exactly('Forty two')
  end

  it 'searches collectors with collector:' do
    collector = create(:user, first_name: 'Nicholas', last_name: 'Thieberger')
    create(:collection, :reindex, title: 'Mine', collector:)
    create(:collection, :reindex, title: 'Theirs')

    advanced('collector: thieberger')

    expect(names).to contain_exactly('Mine')
  end

  it 'searches countries with countries:' do
    vanuatu = create(:country, name: 'Vanuatu')
    create(:collection, :reindex, title: 'Island', countries: [vanuatu])
    create(:collection, :reindex, title: 'Elsewhere')

    advanced('countries: vanuatu')

    expect(names).to contain_exactly('Island')
  end

  it 'finds collections, items and files by language label with languages:' do
    warlpiri = create(:language, name: 'Warlpiri', code: 'wbp')
    collection = create(:collection, :reindex, title: 'Desert', languages: [warlpiri])
    item = create(:item, :reindex, collection:, title: 'Songs', content_languages: [warlpiri])
    create_file(item, 'song.wav')
    create(:item, :reindex, collection:, title: 'Unrelated')

    advanced('languages: warlpiri')

    expect(names).to include('Desert', 'Songs')
    expect(names).not_to include('Unrelated')
    expect(filenames).to contain_exactly('song.wav')
  end

  describe 'text:' do
    let(:open_condition) { create(:access_condition, name: 'Open (subject to agreeing to PDSC access conditions)') }
    let(:item) { create(:item, :reindex, title: 'Kurrama notes', private: false, access_condition: open_condition) }

    before { sign_in create(:user) }

    it "finds a word in a file's extracted text and segments, with segment highlights" do
      create_file(item, 'flat.txt', extracted_content: 'a kurrama wordlist', extracted_content_type: 'text')
      create_file(item, 'paged.pdf', extracted_content: pdf_content('the kurrama word list'), extracted_content_type: 'pdf')
      create_file(item, 'none.pdf', extracted_content: pdf_content('nothing here'), extracted_content_type: 'pdf')

      advanced('text: kurrama')

      expect(names).not_to include('Kurrama notes')
      expect(filenames).to contain_exactly('flat.txt', 'paged.pdf')
      paged = response.parsed_body['entities'].find { |entity| entity.dig('identifiers', 'filename') == 'paged.pdf' }
      expect(paged.dig('searchExtra', 'segments', 0, 'highlight').join).to include('<mark class="font-bold">kurrama</mark>')
    end

    it 'accepts several segment terms in one query' do
      create_file(item, 'paged.pdf', extracted_content: pdf_content('the kurrama word list'), extracted_content_type: 'pdf')

      advanced('text: kurrama AND (text: word OR list)')

      expect(response).to have_http_status(:ok)
      expect(filenames).to contain_exactly('paged.pdf')
    end
  end

  it 'matches every visible Entity for a blank query' do
    create(:collection, :reindex, title: 'Open')
    create(:collection, :reindex, title: 'Hidden', private: true)

    advanced('  ')

    expect(response).to have_http_status(:ok)
    expect(names).to include('Open')
    expect(names).not_to include('Hidden')
  end

  it 'matches a term with no field against the basic search fields' do
    create(:collection, :reindex, title: 'Plain', description: 'Recorded in Yindjibarndi country')
    create(:collection, :reindex, title: 'Other')

    advanced('yindjibarndi country')

    expect(names).to contain_exactly('Plain')
  end

  describe 'errors' do
    it 'rejects an unbalanced bracket with a 422 giving the position' do
      advanced('name: a AND (b OR c')

      expect(response).to have_http_status(:unprocessable_content)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      error = response.parsed_body['error']
      expect(error['message']).to eq('Invalid query at position 12: unclosed bracket')
      expect(error.dig('details', 'violations')).to eq(
        [{ 'field' => 'query', 'message' => 'unclosed bracket', 'value' => 'name: a AND (b OR c', 'position' => 12 }]
      )
    end

    it 'rejects an undeclared field with a 422 naming it' do
      advanced('title: a')

      expect(response).to have_http_status(:unprocessable_content)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      expect(response.parsed_body.dig('error', 'details', 'violations', 0)).to include(
        'message' => "'title' is not an advanced field declared in /capabilities", 'position' => 0
      )
    end

    it 'rejects a query nested too deeply with a 422' do
      advanced("#{'NOT ' * 40}a")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig('error', 'details', 'violations', 0)).to include('message' => 'too deeply nested', 'position' => 128)
    end

    it 'rejects an advanced query longer than 2,000 characters with a 400' do
      advanced('a' * 2001)

      expect(response).to have_http_status(:bad_request)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
      expect(response.parsed_body.dig('error', 'details', 'violations', 0, 'field')).to eq('query')
    end

    it 'rejects an undeclared searchType with a 400' do
      post search_path, params: { searchType: 'fuzzy', query: 'a' }

      expect(response).to have_http_status(:bad_request)
      expect_valid_against_schema(response.parsed_body, 'ValidationError')
    end
  end
end
