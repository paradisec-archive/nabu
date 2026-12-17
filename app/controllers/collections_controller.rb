require 'nabu/spreadsheet'

# rubocop:disable Metrics/ClassLength,Metrics/MethodLength
class CollectionsController < ApplicationController
  # The GeoJSON feeds are consumed by third-party map viewers (e.g. TLCMap) via a cross-site
  # fetch that cannot carry our SameSite session cookie, so they must not require authentication.
  # They expose only public data (see index/show), and collection-level privacy is still enforced
  # by load_and_authorize_resource. Re-add auth and the Nabu access gate for everything except those GeoJSON feeds; every
  # other action - including HTML index/show and search - stays login-gated. (Conditional
  # skip_before_action is unreliable here, so we skip wholesale and re-add with the condition.)
  skip_before_action :authenticate_user!
  skip_before_action :require_nabu_access
  before_action :authenticate_user!, unless: :geo_json_feed?
  before_action :require_nabu_access, unless: :geo_json_feed?

  before_action :find_item, only: %i[show edit]
  before_action :tidy_params, only: %i[create update bulk_update]
  load_and_authorize_resource find_by: :identifier, except: %i[search advanced_search bulk_update bulk_edit]
  authorize_resource only: %i[advanced_search bulk_update bulk_edit]

  include HasReturnToLastSearch
  include HasSearch
  self.search_model = Collection

  def index
    @collections = Collection.where(private: false)

    description = 'PARADISEC (Pacific And Regional Archive for DIgital Sources in Endangered Cultures)'
    description << ' curates digital material about small or endangered languages.'

    respond_to do |format|
      format.geo_json do
        json = {
          type: 'FeatureCollection',
          metadata: {
            id: 'PARADISEC',
            name: 'PARADISEC Collections',
            description:,
            url: 'https://catalog.paradisec.org.au',
            public: true,
            publisher: 'Pacific and Regional Archive for Digital Sources in Endangered Cultures (PARADISEC)',
            contact: 'admin@paradisec.org.au'
          },
          display: {
            basemapGallery: false,
            info: {
              display: 'disabled'
            }
          },
          features: @collections.map { |collection| collection.as_geo_json(repository_collection_url(collection)) }.compact
        }

        render json:
      end
    end
  end

  def show
    @num_items = @collection.items.count
    @num_items_ready = @collection.items.where.not(digitised_on: nil).count
    @num_essences = Essence.where(item_id: @collection.items).count

    # Preload the associations CanCan traverses in can?(:read/:update, item) to avoid N+1 queries.
    # The Item :read/:manage rules match on item_permissions (the item's own grants) and
    # collection_grant_permissions (the parent collection's grants, reached via collection_id);
    # both must be preloaded or can? re-queries the permissions table once per item. :collection
    # is loaded for the `collection: { private: false }` rule and the view's per-item links.
    @items = @collection.items
      .includes(:access_condition, :essences, :admins, :users, :item_permissions, :collection_grant_permissions, :collection)
      .page(params[:items_page]).per(params[:items_per_page])

    sort_column = Item.column_names.include?(params[:sort]) ? params[:sort] : 'identifier'
    sort_direction = params[:direction] == 'desc' ? 'desc' : 'asc'
    @items = @items.order("#{sort_column} #{sort_direction}").load

    @page_title = "Nabu - #{@collection.title}"

    license = @collection.access_condition.name if @collection.access_condition
    rights = @collection.access_condition.name if @collection.access_condition

    respond_to do |format|
      format.html
      format.geo_json do
        json = {
          type: 'FeatureCollection',
          metadata: {
            id: @collection.full_identifier,
            name: @collection.title,
            description: @collection.description || '',
            url: repository_collection_url(@collection),
            public: true,
            publisher: @collection.collector&.name,
            contact: 'admin@paradisec.org.au',
            license:,
            rights:
          },
          display: {
            basemapGallery: false,
            info: {
              display: 'disabled'
            }
          },
          features: @collection.items.accessible_by(current_ability).map { |item| item.as_geo_json(repository_item_url(@collection, item)) }.compact
        }

        render json:
      end
    end
  end

  def new
    @page_title = 'Nabu - Add New Collection'
  end

  def edit
    @page_title = 'Nabu - Edit Collection'
    @num_items = @collection.items.count

    @items = @collection.items.includes(:access_condition, :collection).order(:identifier).page(params[:items_page]).per(params[:items_per_page])
  end

  def create
    # Make the depositor an admin
    @collection.admins << current_user unless @collection.admins.include? current_user

    if @collection.save
      flash[:notice] = 'Collection was successfully created.'

      redirect_to @collection
    else
      @page_title = 'Nabu - Add New Collection'

      render action: 'new'
    end
  end

  def update
    if @collection.update(collection_params)
      flash[:notice] = 'Collection was successfully updated.'
      redirect_to @collection
    else
      @num_items = @collection.items.count

      @items = @collection.items.order(:identifier).page(params[:items_page]).per(params[:items_per_page])
      @page_title = 'Nabu - Edit Collection'

      render action: 'edit'
    end
  end

  def destroy
    response = CollectionDestructionService.destroy(@collection)

    flash[:notice] = response[:messages][:notice]
    flash[:error] = response[:messages][:error]

    if response[:success] && response[:can_undo]
      undo_link = view_context.button_to('undo', revert_version_path(@collection.versions.last), method: :post, class: 'link-button')
      flash[:notice] = flash[:notice] + " (#{undo_link})"
    end

    redirect_to search_collections_path
  end

  def search
    @page_title = 'Nabu - Collections'
    @params = search_params
    @search = build_basic_search

    respond_to do |format|
      format.html
      if can? :search_csv, Collection
        # This uses attributes that an HTML request doesn't use. Some attributes here ought to be eagerly loaded but aren't.
        format.csv do
          response.headers['Content-Type'] = 'text/csv'
          response.headers['Content-Disposition'] = 'attachment; filename=search.csv'
        end
      end
    end
  end

  def advanced_search
    @page_title = 'Nabu - Advanced Search Collections'
    @params = advanced_search_params
    @search = build_advanced_search

    respond_to do |format|
      format.html
      if can? :search_csv, Collection
        # This uses attributes that an HTML request doesn't use. Some attributes here ought to be eagerly loaded but aren't.
        format.csv do
          response.headers['Content-Type'] = 'text/csv'
          response.headers['Content-Disposition'] = 'attachment; filename=search.csv'
          render template: 'collections/search'
        end
      end
    end
  end

  def bulk_edit
    @page_title = 'Nabu - Collections Bulk Update'
    @params = advanced_search_params
    @collection = Collection.new

    @search = build_advanced_search
  end

  def bulk_update
    @collections = Collection.accessible_by(current_ability).where(id: params[:collection_ids].split)

    data = collection_params.to_h
    data.compact_blank!

    # Collect the fields we are appending to
    appendable = {}
    data.each_pair do |k, v|
      next unless k =~ /^bulk_edit_append_(.*)/

      sub_field = ::Regexp.last_match(1)
      appendable[sub_field] = data.delete sub_field if v == '1'
      data.delete k
    end

    invalid_record = false
    @collections.each do |collection|
      appendable.each_pair do |k, v|
        if collection.public_send(k).nil?
          data[k.to_sym] = v if v.present?
        elsif v.present?
          data[k.to_sym] = collection.public_send(k)
        end
      end

      next if collection.update(data)

      invalid_record = true
      @collection = collection
      break
    end

    appendable.each_pair do |k, v|
      data[k.to_sym] = nil
      data["bulk_edit_append_#{k}"] = v
    end

    if invalid_record
      @page_title = 'Nabu - Collections Bulk Update'
      @collection = Collection.new
      @search = build_advanced_search
      render action: 'bulk_edit'
    else
      flash[:notice] = 'Collections were successfully updated.'
      redirect_to bulk_update_collections_path + "?#{params[:original_search_params]}"
    end
  end

  def deposit_form
    raise ActiveRecord::RecordNotFound unless @collection.has_deposit_form?

    location = Nabu::Catalog.instance.deposit_form_url(@collection, as_attachment: true)
    raise ActionController::RoutingError, 'Essence file not found' unless location

    redirect_to location, allow_other_host: true
  end

  def private_ro_crate
    @data = @collection
    @admin_ro_crate = true

    json_data = render_to_string(template: 'api/v1/oni/object_meta_collection', formats: [:json], handlers: [:jb])
    send_data json_data, filename: "#{@collection.identifier}-ro-crate-metadata.json", type: 'application/json', disposition: 'attachment'
  end

  def public_ro_crate
    @data = @collection
    @admin_ro_crate = false

    json_data = render_to_string(template: 'api/v1/oni/object_meta_collection', formats: [:json], handlers: [:jb])
    send_data json_data, filename: "#{@collection.identifier}-ro-crate-metadata.json", type: 'application/json', disposition: 'attachment'
  end

  def essences_csv
    authorize! :essences_csv, @collection

    @essences = @collection.essences.includes(:item).order('items.identifier, essences.filename')

    respond_to do |format|
      format.csv do
        response.headers['Content-Type'] = 'text/csv; charset=utf-8'
        response.headers['Content-Disposition'] = "attachment; filename=#{@collection.identifier}-essences.csv"
      end
    end
  end

  def new_from_metadata
    @collection = Collection.new
  end

  def create_from_spreadsheet
    unless params.key?(:collection)
      @collection ||= Collection.new
      flash.now[:error] = 'No Spreadsheet XLS file submitted'
      render 'new_from_metadata'
      return
    end

    # get XSL data
    data = params[:collection][:metadata].read
    # parse XML file as Spreadsheet
    sheet = Nabu::Spreadsheet.new_of_correct_type(data)
    sheet.parse

    if sheet.valid?
      @collection = sheet.collection
      @collection.save!
      saved_items = 0
      added_items = ''
      failed_items = []
      Item.batching_collection_reindex do
        sheet.items.each do |item|
          item.save!
          saved_items += 1
          added_items += "#{item.identifier}, "
        rescue ActiveRecord::RecordInvalid, ActiveRecord::ValueTooLong => e
          # A bad row (e.g. a title longer than the column allows) shouldn't abort the whole import or
          # surface as a 500 — record it, keep the good rows, and report it back to the uploader.
          failed_items << "#{item.identifier}: #{item.errors.full_messages.presence&.join(', ') || e.message}"
        end
      end
      notice = +"SUCCESS: <b>#{saved_items}</b> items created/updated for collection #{@collection.identifier}<br/>"
      notice << sheet.notices.join('<br/>').truncate(500) << '<br />' unless sheet.notices.empty?
      added = added_items.chomp(', ')
      notice << "<br /><b>Added items:</b> #{added}".truncate(500) << '<br />' if added.present?
      # The session uses the cookie store (4 KB hard limit); keep the flash small enough to fit alongside the rest
      # of the session, otherwise the redirect raises ActionDispatch::Cookies::CookieOverflow after all the work is done.
      flash[:notice] = notice.truncate(1500)
      flash[:error] = "Some items could not be saved:<br/>#{failed_items.join('<br/>')}".truncate(1000) if failed_items.any?

      redirect_to @collection
    else
      @collection ||= Collection.new
      flash.now[:notice] = sheet.notices.join('<br/>').truncate(1000) unless sheet.notices.empty?
      errors = sheet.errors + (sheet.collection&.errors&.full_messages || [])
      flash.now[:error] = errors.join('<br/>').truncate(1000) unless errors.empty?
      render 'new_from_metadata'
    end
  end

  private

  def geo_json_feed?
    request.format.geo_json? && action_name.in?(%w[index show])
  end

  # So we can include things and solve N + 1 queries
  def find_item
    @collection = Collection
                  .includes(
                    :access_condition,
                    :admins,
                    :collector,
                    :countries,
                    :field_of_research,
                    { grants: %i[funding_body] },
                    :languages,
                    :operator,
                    :university,
                    :items
                  )
                  .find_by!(identifier: params[:id])
  end

  def tidy_params
    return unless params[:collection]

    # this is used to allow grants where there is a funding body but no grant id
    if params[:funding_body_ids]
      params[:collection][:grants_attributes] ||= {}
      grants = params[:collection][:grants_attributes].values
      funding_body_ids = params['funding_body_ids'] || []

      solo_funding_body_ids = funding_body_ids.reject { |x| grants.pluck(:funding_body_id).include?(x) }

      # for each funding body that doesn't have grant ids, create an empty grant
      next_index = params[:collection][:grants_attributes].keys.map(&:to_i).max.to_i + 1
      solo_funding_body_ids.each do |x|
        params[:collection][:grants_attributes][next_index.to_s] = { 'funding_body_id' => x, 'grant_identifier' => nil }
        next_index +=1
      end
    end

    params[:collection][:collector_id] = create_contact(params[:collection][:collector_id]) if params[:collection][:collector_id] =~ /^NEWCONTACT:/
  end

  def search_params
    params.permit(
      :search, :page, :per_page, :sort, :direction,
      :countries, :content_languages, :collector_name,
    )
  end

  def advanced_search_params
    params.permit(*SearchableParams::COLLECTION_SEARCH_KEYS)
  end

  def permitted_search_param_keys
    SearchableParams::COLLECTION_SEARCH_KEYS
  end

  def collection_params
    permitted = [
      :title, :description, :region,
      :north_limit, :south_limit, :west_limit, :east_limit,
      :collector_id, :operator_id, :university_id, :field_of_research_id,
      :access_condition_id,
      :bulk_edit_append_title, :bulk_edit_append_description, :bulk_edit_append_region,
      :bulk_edit_append_access_narrative, :bulk_edit_append_metadata_source,
      :bulk_edit_append_orthographic_notes, :bulk_edit_append_media, :bulk_edit_append_comments,
      :bulk_edit_append_tape_location, # :bulk_edit_append_grant_identifier,
      :bulk_edit_append_country_ids, :bulk_edit_append_language_ids,

      :complete, :access_narrative, :metadata_source, :orthographic_notes, :media, :comments,
      :deposit_form_received, :tape_location,

      { language_ids: [], country_ids: [],
        grants_attributes: [
          :id,
          :funding_body_id,
          :grant_identifier,
          :_destroy
        ] }
    ]
    # Only admins may assign or remove grants (edit + read-only access), change the privacy flag, or rename a collection.
    permitted += [:identifier, :private, :bulk_edit_append_admin_ids, { admin_ids: [], user_ids: [] }] if current_user.admin?

    params.require(:collection).permit(*permitted)
  end
end
# rubocop:enable Metrics/ClassLength,Metrics/MethodLength
