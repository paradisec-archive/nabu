require 'rails_helper'

# The Oni /files endpoint lists Essence entities. For each essence the view walks essence.item and
# essence.collection (delegated to item.collection) and calls can?(:read, essence), which checks the
# item's access_condition plus item/collection permission grants. Those associations must be
# eager-loaded or the endpoint fires a per-essence item/collection load (NABU-MZ) plus a latent
# permission-check N+1.
describe 'Oni files listing', :no_catalog_upload, type: :request do
  let(:files_path) { '/api/v1/oni/files' }

  # Distinct collection/item per essence so a genuine N+1 would scale the item/collection query
  # count with the number of rows; eager loading keeps it to a single IN(...) load each.
  def create_essences(count)
    Array.new(count) do
      collection = create(:collection)
      item = create(:item, collection:)
      create(:essence, item:, size: 1_234)
    end
  end

  it 'returns each essence with its item and collection context' do
    essence = create_essences(1).first

    get files_path

    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body['total']).to eq(1)
    file = body['files'].first
    expect(file['filename']).to eq(essence.filename)
    expect(file['memberOf']['name']).to eq(essence.item.title)
    expect(file['rootCollection']['name']).to eq(essence.collection.title)
  end

  it 'does not fire a per-essence item/collection N+1' do
    create_essences(3)

    item_queries = 0
    collection_queries = 0
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
      sql = payload[:sql]
      item_queries += 1 if sql.match?(/FROM ["`]items["`]/)
      collection_queries += 1 if sql.match?(/FROM ["`]collections["`]/)
    end

    get files_path

    ActiveSupport::Notifications.unsubscribe(subscriber)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['total']).to eq(3)
    # Eager loading resolves all three items and collections in one batched query each; a regression
    # to per-row loading would push these to ~3 and fail here.
    expect(item_queries).to be <= 1
    expect(collection_queries).to be <= 1
  end

  it 'lists only the files of the item named by memberOf, and none for a collection' do
    essence, other = create_essences(2)

    get files_path, params: { memberOf: repository_item_url(essence.item.collection, essence.item) }

    expect(response.parsed_body['files'].pluck('filename')).to eq([essence.filename])

    get files_path, params: { memberOf: repository_collection_url(other.item.collection) }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['total']).to eq(0)
  end

  describe 'sorting' do
    let(:collection) { create(:collection) }
    let(:item) { create(:item, collection:) }

    def filenames(response) = response.parsed_body['files'].pluck('filename')

    def create_file(filename, item: self.item, **attributes) = create(:essence, item:, filename:, size: 1_234, **attributes)

    %w[id filename createdAt].each do |sort|
      %w[asc desc].each do |order|
        it "accepts the #{sort} sort in #{order} order" do
          create_file('a.wav')

          get files_path, params: { sort:, order: }

          expect(response).to have_http_status(:ok)
          expect(filenames(response)).to eq(['a.wav'])
        end
      end
    end

    %w[name title originatedOn originated_on created_at updatedAt relevance not_a_field].each do |sort|
      it "rejects the #{sort} sort with a 400 ValidationError" do
        get files_path, params: { sort: }

        expect(response).to have_http_status(:bad_request)
        expect_valid_against_schema(response.parsed_body, 'ValidationError')
        expect(response.parsed_body.dig('error', 'message')).to include(sort)
        expect(response.parsed_body.dig('error', 'details', 'violations')).to include(include('field' => 'sort'))
      end
    end

    it 'sorts by id when no sort is given, in the same numeric order as /entities' do
      %w[file10.wav file2.wav file1.wav].each { |filename| create_file(filename) }

      get files_path
      file_ids = response.parsed_body['files'].pluck('id')
      expect(filenames(response)).to eq(%w[file1.wav file2.wav file10.wav])

      get '/api/v1/oni/entities', params: { memberOf: repository_item_url(collection, item) }
      expect(response.parsed_body['entities'].pluck('id')).to eq(file_ids)
    end

    it 'sorts by filename across items' do
      create_file('b.wav', item: create(:item, collection:, identifier: '001'))
      create_file('a.wav', item: create(:item, collection:, identifier: '002'))

      get files_path, params: { sort: 'filename' }

      expect(filenames(response)).to eq(%w[a.wav b.wav])
    end

    # A signed-in user's permissions add joins to the query.
    [false, true].each do |signed_in|
      it "sorts createdAt by when the file was added, not its entity row, #{signed_in ? 'signed in' : 'signed out'}" do
        sign_in create(:user) if signed_in
        create_file('b.wav', created_at: Time.zone.local(2010)).entity.update!(created_at: Time.zone.local(2025))
        create_file('a.wav', created_at: Time.zone.local(2020)).entity.update!(created_at: Time.zone.local(2024))

        get files_path, params: { sort: 'createdAt' }
        expect(filenames(response)).to eq(%w[b.wav a.wav])

        get files_path, params: { sort: 'createdAt', order: 'desc' }
        expect(filenames(response)).to eq(%w[a.wav b.wav])
      end
    end

    # Zero-padding makes these identifiers' sort keys equal.
    %w[asc desc].each do |order|
      it "pages an id #{order} sort over tied values in a stable order" do
        expected = %w[01.wav 1.wav 001.wav].each { |filename| create_file(filename) }
        expected = expected.reverse if order == 'desc'

        seen = (0..2).flat_map do |offset|
          get files_path, params: { order:, limit: 1, offset: }
          filenames(response)
        end

        expect(seen).to eq(expected)
      end
    end

    # Inserted out of identifier order, so ties must fall back to creation order (entities.id).
    %w[filename createdAt].each do |sort|
      %w[asc desc].each do |order|
        it "pages a #{sort} #{order} sort over tied values in a stable order, broken on id" do
          expected = %w[004 002 007 001 005 003 006].map do |identifier|
            tied_item = create(:item, collection:, identifier:)
            create_file('same.wav', item: tied_item)
            repository_essence_url(collection, tied_item, 'same.wav')
          end
          expected.reverse! if order == 'desc'

          seen = (0..3).flat_map do |page|
            get files_path, params: { sort:, order:, limit: 2, offset: page * 2 }
            response.parsed_body['files'].pluck('id')
          end

          expect(seen).to eq(expected)
        end
      end
    end
  end
end
