require 'rails_helper'
require 'cancan/matchers'

# Consistency oracle between Ability (the canonical read policy) and the search indexes.
#
# Ability (app/models/ability.rb) is the single source of truth for who may :read a
# Collection or Item. The search indexes filter results separately, using a single denormalised
# access_user_ids union per document (the deduped set of everyone-who-can-read) consumed by
# HasSearch#visibility_clauses.
#
# Those two mechanisms must agree: every relationship that Ability says grants :read must
# also make the record findable in search, and vice versa. This spec pins them together so
# they cannot drift - if you add a new read grant to ability.rb, extend the access_user_ids union
# in search_data (and add a row here) or this spec fails. Each grant case below is exercised at
# every level (item edit/read, collection edit/read) so the union is verified to mirror all four
# read paths for items, collections and essences. See the cross-reference notes in ability.rb and
# app/controllers/concerns/has_search.rb.
describe 'Search/Ability authorisation consistency', :search, type: :request do
  let!(:user) { create(:user, :with_grant) }
  let!(:collection) { create(:collection, identifier: 'PRIVCOLL', private: true) }
  let!(:item) { create(:item, identifier: 'SECRETITEM', collection:, private: true) }

  before { sign_in user }

  # Make whatever the reindex callbacks have already written visible to search, without
  # reindexing ourselves - that way we exercise the production callbacks, not the test setup.
  def refresh_search_indexes
    Collection.search_index.refresh
    Item.search_index.refresh
  end

  # Advanced search builds a query from text fields, so give it a term that matches the item;
  # with no term the result list is not rendered. The user filter still applies on top.
  def request_advanced_item_search
    get advanced_search_items_path(full_identifier: item.identifier)
  end

  # Every relationship that ability.rb grants :read on a private Item through.
  item_grants = {
    'item admin' => ->(item, user) { Permission.create!(grantable: item, user:, level: :edit) },
    'item user' => ->(item, user) { Permission.create!(grantable: item, user:, level: :read) },
    'collection user' => ->(item, user) { Permission.create!(grantable: item.collection, user:, level: :read) },
    'collection admin' => ->(item, user) { Permission.create!(grantable: item.collection, user:, level: :edit) }
  }

  # Every relationship that ability.rb grants :read on a private Collection through.
  collection_grants = {
    'collection admin' => ->(collection, user) { Permission.create!(grantable: collection, user:, level: :edit) },
    'collection user' => ->(collection, user) { Permission.create!(grantable: collection, user:, level: :read) },
    'item admin' => ->(collection, user) { Permission.create!(grantable: collection.items.reload.first, user:, level: :edit) },
    'item user' => ->(collection, user) { Permission.create!(grantable: collection.items.reload.first, user:, level: :read) }
  }

  describe 'a private item' do
    it 'is denied read by ability when there is no grant' do
      expect(Ability.new(user)).not_to be_able_to(:read, item)
    end

    context 'when no grant exists, in basic item search' do
      before { get search_items_path }

      it 'hides the item' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to have_no_text(item.full_identifier)
      end
    end

    context 'when no grant exists, in advanced item search' do
      before { request_advanced_item_search }

      it 'hides the item' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to have_no_text(item.full_identifier)
      end
    end

    item_grants.each do |relationship, grant|
      context "when the user is a #{relationship}" do
        before do
          grant.call(item, user)
          refresh_search_indexes
        end

        it 'is granted read by ability' do
          expect(Ability.new(user)).to be_able_to(:read, item.reload)
        end

        it 'is visible in basic item search' do
          get search_items_path
          expect(response.body).to have_text(item.full_identifier)
        end

        it 'is visible in advanced item search' do
          request_advanced_item_search
          expect(response.body).to have_text(item.full_identifier)
        end
      end
    end
  end

  describe 'a private essence' do
    let!(:essence) { create(:essence, item:, size: 1234) }

    def refresh_essence_index
      Essence.search_index.refresh
    end

    # No web page renders an essence search (essences are Oni-API only), so assert directly against
    # the Essence index the same way HasSearch#visibility_clauses does: an essence is visible when it
    # is public OR current_user is in its access_user_ids union. This pins the union to Ability's
    # essence :read paths, which cascade from the item and collection grants.
    def essence_visible_to?(reader)
      Essence.search('*', where: { _or: [{ private: false }, { access_user_ids: reader.id }] }, load: false).map(&:id).include?(essence.id.to_s)
    end

    it 'is denied read by ability when there is no grant' do
      expect(Ability.new(user)).not_to be_able_to(:read, essence)
    end

    it 'is hidden in essence search when there is no grant' do
      refresh_essence_index
      expect(essence_visible_to?(user)).to be(false)
    end

    item_grants.each do |relationship, grant|
      context "when the user is a #{relationship}" do
        before do
          grant.call(item, user)
          refresh_essence_index
        end

        it 'is granted read by ability' do
          expect(Ability.new(user)).to be_able_to(:read, essence.reload)
        end

        it 'is visible in essence search' do
          expect(essence_visible_to?(user)).to be(true)
        end
      end
    end
  end

  describe 'a private collection' do
    it 'is denied read by ability when there is no grant' do
      expect(Ability.new(user)).not_to be_able_to(:read, collection)
    end

    context 'when no grant exists, in basic collection search' do
      before { get search_collections_path }

      it 'hides the collection' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to have_no_text(collection.identifier)
      end
    end

    collection_grants.each do |relationship, grant|
      context "when the user is a #{relationship}" do
        before do
          grant.call(collection, user)
          refresh_search_indexes
        end

        it 'is granted read by ability' do
          expect(Ability.new(user)).to be_able_to(:read, collection.reload)
        end

        it 'is visible in basic collection search' do
          get search_collections_path
          expect(response.body).to have_text(collection.identifier)
        end
      end
    end
  end
end
