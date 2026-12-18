require 'rails_helper'

# These let! blocks seed items that the search matches by content rather than
# referencing them by name, so RSpec/LetSetup flags them. They can't move to a
# `before` hook because nested contexts override the same `item` let; a hook
# would run in addition to the override and double-seed, breaking the expected
# search counts.
# rubocop:disable RSpec/LetSetup
describe 'Item Search', :search, type: :system do
  describe 'Searching of items' do
    let(:search) do
      Item.search(search_term)
    end

    context 'searching by a keyword mentioned in language' do
      let(:language) { 'South Efate, Bislama' }
      let!(:item) { create(:item, :reindex, language: language) }
      let(:search_term) { language }

      it 'has a match' do
        expect(search.total_count).to eq 1
      end
    end

    context 'searching by item identifier' do
      let(:identifier) { 'SomeWords' }
      let!(:item) { create(:item, :reindex, identifier: identifier) }

      context 'search term is longer than 10 characters' do
        let(:identifier) { 'ReallyLongWord' }
        let!(:item) { create(:item, :reindex, identifier: identifier) }

        context 'using a full keyword' do
          let(:search_term) { identifier }

          it 'has a match' do
            expect(search.total_count).to eq 1
          end
        end

        context 'using a partial keyword' do
          let(:search_term) { identifier[0..-2] }

          it 'has a match' do
            expect(search.total_count).to eq 1
          end
        end
      end

      context 'using a full keyword' do
        let(:search_term) { identifier }

        it 'has a match' do
          expect(search.total_count).to eq 1
        end
      end

      context 'using a partial keyword' do
        let(:search_term) { identifier[0..-2] }

        it 'has a match' do
          expect(search.total_count).to eq 1
        end
      end
    end

    context 'searching by full identifier' do
      let(:identifier) { 'House' }
      let!(:item) { create(:item, :reindex, identifier: identifier) }

      context 'search term is longer than 10 characters' do
        let(:identifier) { 'ReallyLongWord' }
        let!(:item) { create(:item, :reindex, identifier: identifier) }

        context 'using a full keyword' do
          let(:search_term) { item.full_identifier }

          it 'has a match' do
            expect(search.total_count).to eq 1
          end
        end

        context 'using a partial keyword' do
          let(:search_term) { item.full_identifier[0..-2] }

          it 'has a match' do
            expect(search.total_count).to eq 1
          end
        end
      end

      context 'using a full keyword' do
        let(:search_term) { item.full_identifier }

        it 'has a match' do
          expect(search.total_count).to eq 1
        end
      end

      context 'using a partial keyword' do
        let(:search_term) { item.full_identifier[0..-2] }

        it 'has a match' do
          expect(search.total_count).to eq 1
        end
      end
    end
  end

  describe 'ItemsController use of Item Search' do
    let!(:country1) { create(:country) }
    let!(:country2) { create(:country) }
    let!(:item1) { create(:item, :reindex, countries: [country1]) }
    let!(:item2) { create(:item, :reindex, countries: [country2]) }

    let!(:user) { create(:user, :with_grant) }

    context 'when user is not signed in' do
      it 'redirects to the login page' do
        visit search_items_path
        expect(page).to have_current_path(new_user_session_path)
      end
    end

    context 'when user is signed in' do
      before do
        sign_in user
        visit search_items_path
      end

      context 'viewing the page' do
        it 'shows advanced search' do
          expect(page).to have_text('Advanced Search')
        end
      end

      context 'running a search' do
        context 'when selecting from the filter lists' do
          it 'filters other lists as well' do
            uri = URI.parse(current_url).request_uri.to_s
            uri += "#{uri.include?('?') ? '&' : '?'}countries=#{country1.name.gsub(' ', '+')}"

            expect(page).to have_text(country2.name)

            click_link country1.name

            expect(URI.parse(current_url).request_uri).to eq(uri)
            expect(page).to have_no_text(country2.name)
          end

          it 'performs search immediately' do
            expect(page).to have_text('2 search results')

            click_link country1.name

            expect(page).to have_text('1 search result')
          end
        end

        context 'when searching by keyword' do
          # TODO: Fix this so that the required: true on the page actually stops this, rather than getting bypassed
          # context 'with no value' do
          #   it 'should maintain current search' do
          #     click_link country1.name
          #     expect(page).to_not have_content(country2.name)
          #
          #     fill_in 'search', with: nil
          #     click_button 'Search'
          #
          #     expect(page).to_not have_content(country2.name)
          #   end
          # end
          context 'with a value' do
            it 'removes facet filters' do
              click_link country1.name
              expect(page).to have_no_text(country2.name)
              fill_in 'search', with: item2.identifier
              click_button 'Search'

              expect(page).to have_text(country2.name)
              expect(page).to have_no_text(country1.name)
            end
          end
        end

        context 'when clearing the search' do
          it 'removes all params and reset search' do
            expect(page).to have_text(country2.name)

            click_link country1.name

            expect(page).to have_no_text(country2.name)

            click_link 'Clear'

            expect(page).to have_text(country2.name)

            expect(URI.parse(current_url).request_uri).to end_with('search') # no query params
          end
        end
      end
    end
  end

  describe 'the content language facet' do
    let(:iso) { create(:language, name: 'Warlpiri', code: 'wbp') }
    let(:glottolog) { create(:language, :glottolog, name: 'Warlpiri', code: 'warl1254') }
    let!(:iso_item) { create(:item, :reindex, content_languages: [iso]) }
    let!(:glottolog_item) { create(:item, :reindex, content_languages: [glottolog]) }

    before do
      login_as create(:user, :with_grant), scope: :user
      visit search_items_path
    end

    it 'lists each Language by its Label, keeping same-named Sources apart' do
      within '#facets' do
        expect(page).to have_link('Warlpiri (wbp) · ISO 639-3')
        expect(page).to have_link('Warlpiri (warl1254) · Glottolog')

        click_link 'Warlpiri (warl1254) · Glottolog'
      end

      expect(page).to have_text('1 search result')
      expect(page).to have_text(glottolog_item.full_identifier)
      expect(page).to have_no_text(iso_item.full_identifier)
    end

    it 'still finds items by a free-text search for the language name' do
      fill_in 'search', with: 'Warlpiri'
      click_button 'Search'

      expect(page).to have_text('2 search results')
    end
  end
end
# rubocop:enable RSpec/LetSetup
