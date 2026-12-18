require 'spec_helper'

describe DownloadsReportService do
  let!(:user) { create(:user) }
  let!(:downloader) { create(:user, country: 'Australia') }

  let(:open_access) { AccessCondition.new({ name: 'Open (subject to agreeing to PDSC access conditions)' }) }
  let!(:collection) { create(:collection) }
  let!(:item) { create(:item, collection:, access_condition: open_access, collector_id: user.id) }
  let!(:essence) { create(:sound_essence, item:) }

  let(:valid_dates) { described_class.new('21 Jan 2015', '', user) }
  let(:invalid_dates) { described_class.new('21 Apr 2015', (Time.now - 1.day).strftime('%d %b %Y'), user) }

  before { create(:download, essence:, user_id: downloader.id) }

  context 'when the user holds a grant on the collection' do
    before { Permission.create!(grantable: collection, user:, level: :read) }

    it 'reports downloads in the date range' do
      expect(valid_dates.send_report).to eq(1)
    end

    it 'reports nothing outside the date range' do
      expect(invalid_dates.send_report).to eq(0)
    end
  end

  context 'when the user holds a grant on the item' do
    before { Permission.create!(grantable: item, user:, level: :read) }

    it 'reports its downloads' do
      expect(valid_dates.send_report).to eq(1)
    end
  end

  context 'when the user is only the collector' do
    it 'reports nothing' do
      expect(valid_dates.send_report).to eq(0)
    end
  end

  context 'when the user holds a grant on another collection' do
    let(:other_collection) { create(:collection) }
    let(:other_item) { create(:item, collection: other_collection, access_condition: open_access) }

    before do
      Permission.create!(grantable: other_collection, user:, level: :read)
      create(:download, essence: create(:sound_essence, item: other_item), user_id: downloader.id)
    end

    it 'reports only that collection' do
      expect(valid_dates.send_report).to eq(1)
    end
  end

  context 'when an admin collected the item' do
    let!(:user) { create(:admin_user) }

    it 'reports its downloads' do
      expect(valid_dates.send_report).to eq(1)
    end
  end
end
