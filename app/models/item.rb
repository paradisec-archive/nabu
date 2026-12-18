# ## Schema Information
#
# Table name: `items`
# Database name: `primary`
#
# ### Columns
#
# Name                           | Type               | Attributes
# ------------------------------ | ------------------ | ---------------------------
# **`id`**                       | `integer`          | `not null, primary key`
# **`access_narrative`**         | `text(16777215)`   |
# **`admin_comment`**            | `text(16777215)`   |
# **`born_digital`**             | `boolean`          |
# **`description`**              | `text(16777215)`   | `not null`
# **`dialect`**                  | `string(255)`      |
# **`digitised_on`**             | `datetime`         |
# **`doi`**                      | `string(255)`      |
# **`east_limit`**               | `float(24)`        |
# **`essences_count`**           | `integer`          |
# **`external`**                 | `boolean`          | `default(FALSE)`
# **`identifier`**               | `string(255)`      | `not null`
# **`ingest_notes`**             | `text(16777215)`   |
# **`language`**                 | `string(255)`      |
# **`metadata_exportable`**      | `boolean`          | `default(FALSE), not null`
# **`metadata_exported_on`**     | `datetime`         |
# **`metadata_imported_on`**     | `datetime`         |
# **`north_limit`**              | `float(24)`        |
# **`original_media`**           | `text(16777215)`   |
# **`originated_on`**            | `date`             |
# **`originated_on_narrative`**  | `text(16777215)`   |
# **`private`**                  | `boolean`          |
# **`received_on`**              | `datetime`         |
# **`region`**                   | `string(255)`      |
# **`south_limit`**              | `float(24)`        |
# **`tapes_returned`**           | `boolean`          |
# **`title`**                    | `string(255)`      | `not null`
# **`tracking`**                 | `text(16777215)`   |
# **`url`**                      | `string(255)`      |
# **`west_limit`**               | `float(24)`        |
# **`created_at`**               | `datetime`         | `not null`
# **`updated_at`**               | `datetime`         | `not null`
# **`access_condition_id`**      | `integer`          |
# **`collection_id`**            | `integer`          | `not null`
# **`collector_id`**             | `integer`          | `not null`
# **`discourse_type_id`**        | `integer`          |
# **`operator_id`**              | `integer`          |
# **`university_id`**            | `integer`          |
#
# ### Indexes
#
# * `index_items_on_access_condition_id`:
#     * **`access_condition_id`**
# * `index_items_on_collection_id`:
#     * **`collection_id`**
# * `index_items_on_collection_id_and_private_and_updated_at`:
#     * **`collection_id`**
#     * **`private`**
#     * **`updated_at`**
# * `index_items_on_collector_id`:
#     * **`collector_id`**
# * `index_items_on_created_at`:
#     * **`created_at`**
# * `index_items_on_discourse_type_id`:
#     * **`discourse_type_id`**
# * `index_items_on_identifier_and_collection_id` (_unique_):
#     * **`identifier`**
#     * **`collection_id`**
# * `index_items_on_operator_id`:
#     * **`operator_id`**
# * `index_items_on_university_id`:
#     * **`university_id`**
# * `index_items_on_updated_at`:
#     * **`updated_at`**
#
class Item < ApplicationRecord
  include IdentifiableByDoi
  include HasBoundaries
  include Entityable
  include SearchSortable
  include ActionView::Helpers::SanitizeHelper
  include ActionView::Helpers::TagHelper
  include ActionView::Helpers::OutputSafetyHelper

  has_paper_trail
  nilify_blanks

  belongs_to :collection
  belongs_to :collector, class_name: 'User'
  belongs_to :operator, class_name: 'User', optional: true
  belongs_to :university, optional: true
  belongs_to :access_condition, optional: true
  belongs_to :discourse_type, optional: true

  has_many :item_countries, dependent: :destroy
  has_many :countries, through: :item_countries, validate: true,
                       after_add: :search_dependents_changed!, after_remove: :search_dependents_changed!

  has_many :item_subject_languages, dependent: :destroy
  has_many :subject_languages, through: :item_subject_languages, source: :language, validate: true

  has_many :item_content_languages, dependent: :destroy
  has_many :content_languages, through: :item_content_languages, source: :language, validate: true,
                               after_add: :search_dependents_changed!, after_remove: :search_dependents_changed!

  # Access grants live in the single polymorphic `permissions` table (see Permission). These are
  # exposed to Ability/CanCanCan as plain (non-polymorphic) associations keyed on grantable_id
  # with a grantable_type scope: unlike a polymorphic `as: :grantable` association, this lets
  # accessible_by build correctly-aliased SQL joins. `item_permissions` is the item's own grants.
  has_many :item_permissions, -> { where(grantable_type: 'Item') }, foreign_key: :grantable_id, class_name: 'Permission', dependent: :destroy
  # The item's collection's grants, reached directly (permissions.grantable_id = items.collection_id)
  # rather than nested under `collection:`. Keeping every permission join at the top level of the
  # Item ruleset is what lets accessible_by align its JOIN and WHERE aliases for the one table.
  has_many :collection_grant_permissions, -> { where(grantable_type: 'Collection') },
           primary_key: :collection_id, foreign_key: :grantable_id, class_name: 'Permission'

  # The `admins`/`users` names are preserved as level-scoped (polymorphic) associations so the
  # `admin_ids=`/`user_ids=` form setters and the show views stay unchanged: admins are edit-level
  # grantees, users are read-level grantees.
  has_many :edit_permissions, -> { where(level: :edit) }, as: :grantable, class_name: 'Permission'
  has_many :admins, through: :edit_permissions, validate: true, source: :user

  has_many :read_permissions, -> { where(level: :read) }, as: :grantable, class_name: 'Permission'
  has_many :users, through: :read_permissions, validate: true, source: :user

  has_many :item_agents, dependent: :destroy
  has_many :agents, through: :item_agents, validate: true, source: :user

  has_many :item_data_categories, dependent: :destroy
  has_many :data_categories, through: :item_data_categories, validate: true,
                             after_add: :search_dependents_changed!, after_remove: :search_dependents_changed!

  has_many :item_data_types, dependent: :destroy
  has_many :data_types, through: :item_data_types, validate: true,
                        after_add: :search_dependents_changed!, after_remove: :search_dependents_changed!

  has_many :essences, dependent: :restrict_with_exception
  has_many :comments, as: :commentable, dependent: :destroy

  # require presence of these three fields.
  validates :identifier,
            presence: true,
            uniqueness: { case_sensitive: false, scope: %i[collection_id identifier] },
            format: { with: /\A[a-zA-Z0-9_]*\z/, message: "error - only letters and numbers and '_' allowed" },
            length: { in: 2..30 }
  validates :title, presence: true, length: { maximum: 255 }

  validates :north_limit, numericality: { greater_than_or_equal_to: -90, less_then_or_equal_to: 90 }, allow_nil: true
  validates :south_limit, numericality: { greater_than_or_equal_to: -90, less_then_or_equal_to: 90 }, allow_nil: true
  validates :west_limit, numericality: { greater_than_or_equal_to: -180, less_then_or_equal_to: 180 }, allow_nil: true
  validates :east_limit, numericality: { greater_than_or_equal_to: -180, less_then_or_equal_to: 180 }, allow_nil: true

  # Reject implausible historical dates such as a mistyped year like '0004'. These break downstream
  # consumers - notably DataCite DOI minting, whose publicationYear must match a 4-digit pattern.
  validate :dates_not_before_1000_ad

  bulk = %i[
    bulk_edit_append_title bulk_edit_append_description bulk_edit_append_region
    bulk_edit_append_originated_on_narrative bulk_edit_append_url bulk_edit_append_language
    bulk_edit_append_dialect bulk_edit_append_original_media bulk_edit_append_ingest_notes
    bulk_edit_append_tracking bulk_edit_append_access_narrative bulk_edit_append_admin_comment
    bulk_edit_append_country_ids bulk_edit_append_subject_language_ids bulk_edit_append_content_language_ids
    bulk_edit_append_admin_ids bulk_edit_append_user_ids bulk_edit_append_data_category_ids bulk_edit_append_data_type_ids

    bulk_delete_country_ids bulk_delete_subject_language_ids
    bulk_delete_content_language_ids bulk_delete_data_category_ids bulk_delete_data_type_ids
  ]
  attr_reader(*bulk)

  accepts_nested_attributes_for :item_agents, allow_destroy: true, reject_if: :all_blank

  delegate :name, to: :collector, prefix: true, allow_nil: true
  delegate :sortname, to: :collector, prefix: true, allow_nil: true
  delegate :name, to: :operator, prefix: true, allow_nil: true
  delegate :name, to: :university, prefix: true, allow_nil: true
  delegate :name, to: :discourse_type, prefix: true, allow_nil: true
  delegate :name, to: :access_condition, prefix: true, allow_nil: true

  paginates_per 10

  after_initialize :prefill

  before_save :propagate_collector
  after_save :update_collection_countries_and_languages
  after_save :update_catalog_metadata

  after_commit :sync_collection_entity
  after_commit :sync_essence_entities
  after_commit :reindex_search_dependents

  PENDING_COLLECTION_REINDEX = :item_pending_collection_reindex

  # Reindexes each collection whose items changed once, after the block, instead of once per item save.
  def self.batching_collection_reindex
    return yield if ActiveSupport::IsolatedExecutionState[PENDING_COLLECTION_REINDEX]

    pending = ActiveSupport::IsolatedExecutionState[PENDING_COLLECTION_REINDEX] = Set.new
    begin
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[PENDING_COLLECTION_REINDEX] = nil
    end
    Collection.where(id: pending.to_a).reindex(mode: :async) if pending.any?
  end

  scope :public_items, -> { joins(:collection).where(private: false, collection: { private: false }) }
  scope :with_grant_for, lambda { |user|
    where(id: user.permissions.on(Item).select(:grantable_id))
      .or(where(collection_id: user.permissions.on(Collection).select(:grantable_id)))
  }
  scope :reported_to, ->(user) { user.admin? ? where(collector_id: user.id) : with_grant_for(user) }

  def default_map_boundaries?
    return false unless north_limit && south_limit && east_limit && west_limit

    (north_limit - 80.0).abs < Float::EPSILON &&
      (south_limit - -80.0).abs < Float::EPSILON &&
      (east_limit - -40.0).abs < Float::EPSILON &&
      (west_limit - -20.0).abs < Float::EPSILON
  end

  def propagate_collector
    return unless collector_id_changed?

    unless collector_id_was.nil?
      collector_was = User.find(collector_id_was)
      # we're removing one item from the users's 'owned' items
      collector_was.collector = (collector_was.owned_items.count + collector_was.owned_collections.count - 1).positive?
      collector_was.save
    end
    collector.collector = true
    collector.save
  end

  def public?
    !private && !collection.private
  end

  def full_identifier
    "#{collection.identifier}-#{identifier}"
  end

  def xml_key
    "paradisec.org.au/item/#{full_identifier}"
  end

  def essence_types
    essences.map(&:type).uniq
  end

  def prefill
    return unless new_record?
    return unless collection

    self.university_id ||= collection.university_id
    self.collector_id ||= collection.collector_id
    self.operator_id ||= collection.operator_id

    self.region ||= collection.region
    self.north_limit ||= collection.north_limit
    self.south_limit ||= collection.south_limit
    self.west_limit ||= collection.west_limit
    self.east_limit ||= collection.east_limit
    self.country_ids ||= collection.country_ids
    self.subject_language_ids ||= collection.language_ids
    self.content_language_ids ||= collection.language_ids

    self.access_condition_id ||= collection.access_condition_id
    self.access_narrative ||= collection.access_narrative
    self.private ||= collection.private
  end

  def inherit_details_from_collection(override = false)
    return unless collection

    inherited_attributes = {
      subject_languages: collection.languages,
      content_languages: collection.languages,
      access_condition: collection.access_condition,
      operator: collection.operator,
      countries: collection.countries,
      north_limit: collection.north_limit,
      south_limit: collection.south_limit,
      east_limit: collection.east_limit,
      west_limit: collection.west_limit,
      access_narrative: collection.access_narrative,
      region: collection.region
    }

    unless override
      # by default, only inherit attributes which don't already have a value
      existing_attributes = Hash[*inherited_attributes.keys.map do |key|
                                    val = public_send(key)
                                    [key.to_sym, val] if val.present?
                                  end.reject { |x| x.nil? }.flatten(1)]
      # -> this merge causes the current attribute value to replace the inherited one before we update
      inherited_attributes = inherited_attributes.merge(existing_attributes)
    end
    # since the attributes here are already explicitly whitelisted, just inherit them and don't add to attr_accessible

    inherited_attributes.each_pair do |key, val|
      public_send("#{key}=", val)
    end
    save
  end

  def self.sortable_columns
    %w[full_identifier identifier title collector_sortname created_at updated_at language countries essences_count]
  end

  searchkick geo_shape: [:bounds], locations: [:location], word_start: %i[identifier full_identifier collection_identifier], deep_paging: true,
             merge_mappings: true, mappings: { properties: Language::SEARCH_MAPPINGS }

  def self.search_includes
    includes = %i[
      collection collector countries operator essences university content_languages
      data_categories data_types discourse_type access_condition subject_languages admins users
    ]
    includes << { item_agents: %i[user agent_role] }

    includes
  end

  # Single field holding the deduped union of user ids allowed to see a private item. Consumed by
  # HasSearch#visibility_clauses to filter search results. This is the denormalised mirror of the
  # Item :read grants in app/models/ability.rb - keep the two in step (see access_user_ids in
  # search_data). The consistency is pinned by spec/requests/search_authorisation_consistency_spec.rb.
  def self.search_user_fields
    %i[access_user_ids]
  end

  def self.search_agg_fields
    %i[content_languages countries collector_name encodingFormat entity_type]
  end

  def self.search_text_fields
    %i[
      full_identifier
      title description
      originated_on_narrative url language dialect region ingest_notes tracking
      filename original_media access_narrative admin_comment
    ]
  end

  def self.search_filter_fields
    %i[
      private external
      title_blank description_blank
      originated_on_blank originated_on_narrative_blank url_blank language_blank dialect_blank region_blank original_media_blank admin_comment_blank
      received_on_blank digitised_on_blank metadata_imported_on_blank metadata_exported_on_blank ingest_notes_blank tracking_blank access_narrative_blank
      collector_id country_ids subject_language_ids content_language_ids operator_id university_id data_category_ids data_type_ids discourse_type_id agent_ids
      admin_ids user_ids access_condition_id
      mimetype framesPerSecond samplerate channels
      metadata_exportable born_digital tapes_returned
      created_at_blank updated_at_blank
      created_at updated_at
    ]
  end

  def self.search_date_fields
    %i[created_at updated_at originated_on received_on digitised_on metadata_imported_on metadata_exported_on]
  end

  def self.search_staff_fields
    %i[ingest_notes tracking admin_comment]
  end

  def self.search_highlight_fields
    %i[title description]
  end

  scope :search_import,
        lambda {
          includes(:content_languages, :subject_languages, :countries, :university, :data_types, :data_categories, :discourse_type,
                   :essences, :collector, :operator,
                   :admins, :users, :item_agents,
                   :access_condition,
                   collection: %i[admins users]
                  )
        }

  def search_data
    # Computed once and reused for both the facet fields and the access_user_ids union below.
    admin_ids = admins.map(&:id)
    user_ids = users.map(&:id)
    collection_admin_ids = collection.admins.map(&:id)
    collection_user_ids = collection.users.map(&:id)
    content_language_labels = content_languages.map(&:label).uniq
    subject_language_labels = subject_languages.map(&:label).uniq

    data = {
      # Full text plus advanced search
      entity_type: 'Item',
      id:,
      identifier:,
      collection_identifier: collection.identifier,
      full_identifier:,
      title:,
      # Sort values for cross-index Oni search. title_sort is plain downcased prose; full_identifier_sort
      # is number-aware (downcased + zero-padded numeric runs) so AA1-2 sorts before AA1-10.
      title_sort: title&.downcase,
      full_identifier_sort: self.class.natural_sort_key(full_identifier),
      description:,
      region:,
      dialect:,
      language:,
      discourse_type_name:,
      access_narrative:,
      ingest_notes:,
      tracking:,
      admin_comment:,
      original_media:,
      url:,
      originated_on_narrative:,

      # Extra things for basic full text search
      collector_name:,
      collector_sortname:,
      university_name:,
      operator_name:,
      languages_with_code: content_language_labels,
      **Language.search_data(content_languages, labelled: content_languages + subject_languages),
      content_languages: content_language_labels,
      subject_languages: subject_language_labels,
      countries: country_names,
      country_codes: countries.map(&:code).uniq,
      data_categories: data_category_names,
      data_types: data_type_names,
      filename: essences.map(&:filename).uniq,
      mimetype: essences.map(&:mimetype).uniq,
      samplerate: essences.filter_map(&:samplerate).uniq,
      framesPerSecond: essences.filter_map(&:fps).uniq,
      channels: essences.filter_map(&:channels).uniq,

      # Oni
      encodingFormat: essences.map(&:mimetype).uniq,
      rootCollection: collection.identifier,
      root_collection_label: collection.facet_label,

      external:,
      private: !public?,
      essences_count:,

      # Link models for dropdowns and aggs
      content_language_ids: content_languages.map(&:id).uniq,
      data_category_ids: data_categories.map(&:id).uniq,
      data_type_ids: data_types.map(&:id).uniq,
      subject_language_ids: subject_languages.map(&:id).uniq,
      collection_id:,
      collector_id:,
      operator_id:,
      country_ids: countries.map(&:id).uniq,
      university_id:,
      access_condition_id:,
      discourse_type_id:,
      # admin_ids/user_ids survive as the advanced-search "Edit access"/"Read/Download access" facets
      # (see search_filter_fields).
      admin_ids: admin_ids.uniq,
      agent_ids: item_agents.map(&:user_id).uniq,
      user_ids: user_ids.uniq,
      # Read-visibility union: item editors + read-grantees + collection editors + read-grantees.
      # Consumed by HasSearch#visibility_clauses.
      access_user_ids: (admin_ids + user_ids + collection_admin_ids + collection_user_ids).uniq,
      originated_on:,
      metadata_exportable:,
      born_digital:,
      tapes_returned:,

      received_on: received_on&.to_date,
      digitised_on: digitised_on&.to_date,
      metadata_imported_on: metadata_imported_on&.to_date,
      metadata_exported_on: metadata_exported_on&.to_date,

      # Oni
      access_condition_name: access_condition&.name,

      created_at: created_at.to_date,
      updated_at: updated_at.to_date
    }

    if coordinates?
        data[:location] = { lon: center_coordinate[0], lat: center_coordinate[1] }
        if north_limit == south_limit && east_limit == west_limit
          # TODO: SHould this be allowed in the data?
          data[:bounds] = { type: 'point', coordinates: [west_limit, north_limit] }
        else
         data[:bounds] = {
                          type: 'polygon',
                          coordinates: [[
                            [west_limit, north_limit],
                            [east_limit, north_limit],
                            [east_limit, south_limit],
                            [west_limit, south_limit],
                            [west_limit, north_limit]
                          ]]
                        }
        end
    end

    # Things we want to check blankness of
    blank_fields = %i[
      title description originated_on originated_on_narrative url language dialect region original_media received_on
      digitised_on ingest_notes metadata_imported_on metadata_exported_on tracking access_narrative admin_comment
    ]
    blank_fields.each do |field|
      data["#{field}_blank"] = public_send(field).blank?
    end

    data
  end

  def next_item
    Item.where(collection_id: collection).order(:identifier).where('identifier > ?', identifier).first
  end

  def prev_item
    Item.where(collection_id: collection).order(:identifier).where('identifier < ?', identifier).last
  end

  def citation
    cite = ActiveSupport::SafeBuffer.new
    cite << "#{collector.name} (collector)" if collector
    item_agents.group_by(&:user).each do |user, ias|
      cite << ', ' unless cite.empty?
      cite << "#{user.name} (#{ias.map { |ia| ia.agent_role.name }.join(', ')})"
    end
    cite << ", #{originated_on.year}" if originated_on
    cite << '. ' unless cite.empty?
    cite << content_tag(:i, title)
    cite << '. '
    last = essence_types.count - 1
    essence_types.each_with_index do |type, index|
      cite << type
      cite << (index == last ? '. ' : '/')
    end
    cite << " #{collection.identifier}-#{identifier} at catalog.paradisec.org.au."
    cite << (doi ? " https://dx.doi.org/#{doi}" : " #{full_path}")
    cite
  end

  def coordinates?
    (north_limit && north_limit != 0) ||
      (south_limit && south_limit != 0) ||
      (west_limit && west_limit != 0) ||
      (east_limit && east_limit != 0)
  end

  def country_names
    countries.map(&:name).uniq.sort
  end

  def data_category_names
    data_categories.map(&:name).uniq
  end

  def data_type_names
    data_types.map(&:name).uniq
  end

  def csv_countries
    countries.map(&:name).join(';')
  end

  def csv_content_languages
    content_languages.map(&:name).join(';')
  end

  def csv_subject_languages
    subject_languages.map(&:name).join(';')
  end

  def csv_data_categories
    data_categories.map(&:name).join(';')
  end

  def csv_data_types
    data_types.map(&:name).join(';')
  end

  def csv_item_agents
    result = ''
    item_agents.each do |agent|
      result += "#{agent.user.name} (#{agent.agent_role.name});"
    end
    result
  end

  def csv_filenames
    essences.map(&:filename).join(';')
  end

  def csv_mimetypes
    essences.map(&:mimetype).join(';')
  end

  def csv_fps_values
    essences.map(&:fps).join(';')
  end

  def csv_samplerates
    essences.map(&:samplerate).join(';')
  end

  def csv_channel_counts
    essences.map(&:channels).join(';')
  end

  # OAI-MPH mappings for OLAC
  # If we need to later on we can generate the XML directly
  # TODO
  # - The <request> header doesn't have the params to the request as XML attributes
  def to_olac
    xml = ::Builder::XmlMarkup.new
    xml.tag! 'olac:olac', OAI::Provider::Metadata::Olac.instance.header_specification do
      xml.tag! 'dc:publisher', 'Pacific and Regional Archive for Digital Sources in Endangered Cultures (PARADISEC)'
      xml.tag! 'dc:title', title

      xml.tag! 'dc:identifier', full_identifier
      unless external?
        xml.tag! 'dc:identifier', "http://catalog.paradisec.org.au/repository/#{collection.identifier}/#{identifier}",
                 'xsi:type' => 'dcterms:URI'
      end
      xml.tag! 'dc:identifier', url if url?

      xml.tag! 'dc:subject', 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'language_documentation'

      if originated_on
        xml.tag! 'dcterms:created', originated_on, 'xsi:type' => 'dcterms:W3CDTF'
        xml.tag! 'dc:date', originated_on, 'xsi:type' => 'dcterms:W3CDTF'
      end

      essences.each do |essence|
        xml.tag! 'dcterms:tableOfContents', "http://catalog.paradisec.org.au/repository/#{collection.identifier}/#{identifier}/#{essence.filename}",
                 'xsi:type' => 'dcterms:URI'
      end

      xml.tag! 'dc:contributor', collector_name, 'xsi:type' => 'olac:role', 'olac:code' => 'compiler' if collector

      item_agents.each do |agent|
        xml.tag! 'dc:contributor', agent.user.name, 'xsi:type' => 'olac:role', 'olac:code' => agent.agent_role.name
      end

      subject_languages.each { |language| olac_language_tag(xml, 'dc:subject', language) }
      content_languages.each { |language| olac_language_tag(xml, 'dc:language', language) }

      format = ''
      format += "Digitised: #{digitised_on? ? 'yes' : 'no'}"
      format += "\nMedia: #{original_media}" if original_media.present?
      format += "\nAudio Notes: #{ingest_notes}" if ingest_notes.present?
      xml.tag! 'dc:format', format
      countries.each do |country|
        xml.tag! 'dc:coverage', country.code, 'xsi:type' => 'dcterms:ISO3166'
      end

      if coordinates?
        location = ''
        location += "northlimit=#{north_limit}; southlimit=#{south_limit}; "
        location += "westlimit=#{west_limit}; eastlimit=#{east_limit}"
        xml.tag! 'dc:coverage', location, 'xsi:type' => 'dcterms:Box'
      end

      data_categories.each do |data_category|
        case data_category.name
        when 'historical reconstruction', 'historical_text'
          xml.tag! 'dc:subject', 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'historical_linguistics'
        when 'language description'
          xml.tag! 'dc:type', 'xsi:type' => 'olac:linguistic-type', 'olac:code' => 'language_description'
          xml.tag! 'dc:subject', 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'language_documentation'
        when 'lexicon'
          xml.tag! 'dc:type', 'xsi:type' => 'olac:linguistic-type', 'olac:code' => 'lexicon'
          xml.tag! 'dc:subject', 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'lexicography'
        when 'primary text'
          xml.tag! 'dc:type', 'xsi:type' => 'olac:linguistic-type', 'olac:code' => 'primary_text'
          xml.tag! 'dc:subject', 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'text_and_corpus_linguistics'
        when 'song'
          xml.tag! 'dc:subject', ' xsi:type' => 'olac:discourse-type', 'olac:code' => 'singing'
        when 'typological analysis'
          xml.tag! 'dc:subject', data_category.name, 'xsi:type' => 'olac:linguistic-field', 'olac:code' => 'typology'
        when 'instrumental music'
          xml.tag! 'dc:type', 'instrumental music'
        else
          # ignore
        end
      end

      data_types.each do |data_type|
        xml.tag! 'dc:type', data_type.name, 'xsi:type' => 'dcterms:DCMIType'
      end

      if access_condition
        access = access_condition.name
        access += ", #{access_narrative}" if access_narrative.present?
        xml.tag! 'dcterms:accessRights', access
        xml.tag! 'dc:rights', access_condition.name
      end

      xml.tag! 'dcterms:bibliographicCitation', strip_tags(citation)
      xml.tag! 'dc:description', (description + ". Language as given: #{language}")
    end

    xml.target!
  end

  def to_param
    identifier
  end

  def olac_language_tag(xml, element, language)
    return xml.tag!(element, language.olac_text) unless language.iso639_3?

    xml.tag! element, 'xsi:type' => 'olac:language', 'olac:code' => language.code
  end

  # ensure the collection mentions all countries and languages present in the item
  def update_collection_countries_and_languages
    collection_updated = false

    new_item_countries = countries - collection.countries
    if new_item_countries.any?
      collection.countries.concat new_item_countries
      collection_updated = true
    end

    new_languages = Set.new
    new_languages += content_languages
    new_languages += subject_languages
    new_languages -= collection.languages
    if new_languages.any?
      collection.languages.concat new_languages.to_a
      collection_updated = true
    end

    return unless collection_updated

    collection.save
  end

  def access_class
    AccessCondition.access_classification(access_condition)
  end

  def bulk_deleteable
    @bulk_deleteable ||= {}
  end

  def update_catalog_metadata
    CatalogMetadataJob.enqueue_debounced(self, true)
  end

  def center_coordinate
    return [] unless coordinates?

    [center_longitude, (north_limit + south_limit) / 2]
  end

  def as_geo_json(url)
    date = originated_on.to_time if originated_on
    date ||= created_at

    json = {
      type: 'Feature',
      geometry: {
        type: 'Point',
        coordinates: center_coordinate
      },
      properties: {
        id: full_identifier,
        name: title,
        url:,
        public: true,
        publisher: collector.name,
        contact: 'admin@paradisec.org.au',
        udatestart: date.to_i * 1000
      }
    }

    json[:properties][:description] = description if description
    json[:properties][:languages] = subject_languages.map(&:label).join(', ') unless subject_languages.empty?
    json[:properties][:countries] = countries.map(&:name_with_code).join(', ') unless countries.empty?
    json[:properties][:license] = access_condition.name if access_condition
    json[:properties][:rights] = access_condition.name if access_condition

    json
  end

  def self.ransackable_attributes(_ = nil)
    %w[
      access_condition_id access_narrative admin_comment born_digital collection_id
      collector_id created_at description dialect digitised_on discourse_type_id doi
      east_limit essences_count external id identifier ingest_notes language
      metadata_exportable metadata_exported_on metadata_imported_on north_limit
      operator_id original_media originated_on originated_on_narrative private received_on
      region south_limit tapes_returned title tracking university_id updated_at url west_limit
    ]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[
      access_condition admins agents collection collector comments content_languages countries
      data_categories data_types discourse_type essences item_agents permissions
      item_content_languages item_countries item_data_categories item_data_types
      item_subject_languages operator subject_languages university users versions
    ]
  end

  private

  def dates_not_before_1000_ad
    { originated_on:, received_on:, digitised_on: }.each do |field, value|
      next if value.blank?

      errors.add(field, 'must not be before 1000 AD') if value.year < 1000
    end
  end

  def sync_collection_entity
    return unless previously_new_record? || destroyed? || saved_change_to_collection_id?

    collection&.entity&.update!(items_count: collection.items.count)
  end

  def sync_essence_entities
    return unless saved_change_to_private? || saved_change_to_originated_on?

    computed_private = private? || collection.private?
    Entity.where(entity_type: 'Essence', entity_id: essences.select(:id)).update_all(private: computed_private, originated_on:)
  end

  # Essence and Collection search documents copy item fields.
  def reindex_search_dependents
    copied_fields_changed = @search_dependents_changed || saved_change_to_discourse_type_id?
    @search_dependents_changed = false

    if copied_fields_changed || saved_change_to_private? || saved_change_to_collector_id? || saved_change_to_operator_id? || saved_change_to_originated_on?
      essences.reindex(mode: :async)
    end

    moved = saved_change_to_collection_id? && !previously_new_record?
    reindex_collections([collection_id, collection_id_previously_was]) if copied_fields_changed || destroyed? || moved
  end

  def search_dependents_changed!(_record)
    @search_dependents_changed = true
  end

  def reindex_collections(ids)
    pending = ActiveSupport::IsolatedExecutionState[PENDING_COLLECTION_REINDEX]
    return pending.merge(ids) if pending

    Collection.where(id: ids).reindex(mode: :async)
  end

  def entity_sync_attributes
    %i[title private originated_on collection_id identifier]
  end

  def entity_attributes
    {
      entity: self,
      identifier: full_identifier,
      member_of: collection&.identifier,
      title:,
      originated_on:,
      media_types: essences.distinct.pluck(:mimetype).compact.sort.join(',').presence,
      private:,
      items_count: 0,
      essences_count: essences.count
    }
  end
end
