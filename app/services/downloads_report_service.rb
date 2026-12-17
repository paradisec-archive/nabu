class DownloadsReportService
  def initialize(date_from, date_to, user)
    @date_from = transform_date(date_from) || (Date.today - 1.year)
    @date_to = transform_date(date_to) || Date.today
    @user = user
  end

  def send_report
    @results = ActiveRecord::Base.connection.select_all(query_sql)

    if @results.any?
      DownloadsReportMailer.downloads_email(@user, @results, @date_from, @date_to).deliver

      @results.count
    else
      0
    end
  end

  private

  def transform_date(date_string)
    if date_string.present?
      Date.parse(date_string)
    else
      nil
    end
  end

  def query_sql
    active_date_from = @date_from - 1.day
    active_date_to = @date_to + 1.day

    Download
      .joins(:user, essence: { item: :collection })
      .where(essences: { item_id: Item.with_grant_for(@user).select(:id) })
      .where('downloads.created_at BETWEEN ? AND ?', active_date_from.to_fs(:db), active_date_to.to_fs(:db))
      .select('downloads.created_at, users.country, collections.title AS collection_title, essences.filename, items.title AS item_title')
      .to_sql
  end
end
