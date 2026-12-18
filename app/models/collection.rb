# ## Schema Information
#
# Table name: `collections`
# Database name: `primary`
#
# ### Columns
#
# Name                         | Type               | Attributes
# ---------------------------- | ------------------ | ---------------------------
# **`id`**                     | `integer`          | `not null, primary key`
# **`access_narrative`**       | `text(16777215)`   |
# **`comments`**               | `text(16777215)`   |
# **`complete`**               | `boolean`          |
# **`deposit_form_received`**  | `boolean`          |
# **`description`**            | `text(16777215)`   | `not null`
# **`doi`**                    | `string(255)`      |
# **`east_limit`**             | `float(24)`        |
# **`has_deposit_form`**       | `boolean`          |
# **`identifier`**             | `string(255)`      | `not null`
# **`media`**                  | `text(65535)`      |
# **`metadata_source`**        | `string(255)`      |
# **`north_limit`**            | `float(24)`        |
# **`orthographic_notes`**     | `string(255)`      |
# **`private`**                | `boolean`          |
# **`region`**                 | `string(255)`      |
# **`south_limit`**            | `float(24)`        |
# **`tape_location`**          | `string(255)`      |
# **`title`**                  | `string(255)`      | `not null`
# **`west_limit`**             | `float(24)`        |
# **`created_at`**             | `datetime`         | `not null`
# **`updated_at`**             | `datetime`         | `not null`
# **`access_condition_id`**    | `integer`          |
# **`collector_id`**           | `integer`          | `not null`
# **`field_of_research_id`**   | `integer`          |
# **`operator_id`**            | `integer`          |
# **`university_id`**          | `integer`          |
#
# ### Indexes
#
# * `index_collections_on_access_condition_id`:
#     * **`access_condition_id`**
# * `index_collections_on_collector_id`:
#     * **`collector_id`**
# * `index_collections_on_created_at`:
#     * **`created_at`**
# * `index_collections_on_field_of_research_id`:
#     * **`field_of_research_id`**
# * `index_collections_on_identifier` (_unique_):
#     * **`identifier`**
# * `index_collections_on_operator_id`:
#     * **`operator_id`**
# * `index_collections_on_private`:
#     * **`private`**
# * `index_collections_on_university_id`:
#     * **`university_id`**
# * `index_collections_on_updated_at`:
#     * **`updated_at`**
#

# rubocop:disable Metrics/ClassLength
class Collection < ApplicationRecord
  include IdentifiableByDoi
  include HasBoundaries
  include Entityable
  include SearchSortable
  include ActionView::Helpers::TagHelper
  include ActionView::Helpers::OutputSafetyHelper

  has_paper_trail
  nilify_blanks

  belongs_to :collector, class_name: 'User'
  belongs_to :operator, class_name: 'User', optional: true
  belongs_to :university, optional: true
  belongs_to :field_of_research, optional: true
  belongs_to :access_condition, optional: true

  has_many :grants
  accepts_nested_attributes_for :grants, allow_destroy: true

  has_many :items, dependent: :restrict_with_exception
  accepts_nested_attributes_for :items

  has_many :collection_languages, dependent: :destroy
  has_many :languages, through: :collection_languages, validate: true

  has_many :subject_languages, -> { distinct }, through: :items
  has_many :content_languages, -> { distinct }, through: :items
  has_many :essences, through: :items
  has_many :data_categories, -> { distinct }, through: :items
  has_many :data_types, -> { distinct }, through: :items
  has_many :discourse_types, -> { distinct }, through: :items, source: :discourse_type

  has_many :collection_countries, dependent: :destroy
  has_many :countries, through: :collection_countries, validate: true
  has_many :item_countries, -> { distinct }, through: :items, source: :countries

  # Access grants live in the single polymorphic `permissions` table (see Permission). Exposed to
  # Ability/CanCanCan as a plain (non-polymorphic) association keyed on grantable_id with a
  # grantable_type scope, so accessible_by builds correctly-aliased SQL joins. Named differently
  # from Item#item_permissions so a query joining both (item reachable via its collection's grant)
  # gets distinct join aliases — the collision the four distinct old tables used to avoid.
  has_many :collection_permissions, -> { where(grantable_type: 'Collection') }, foreign_key: :grantable_id, class_name: 'Permission', dependent: :destroy

  # The `admins`/`users` names are preserved as level-scoped (polymorphic) associations so the
  # `admin_ids=`/`user_ids=` form setters and the show views stay unchanged: admins are edit-level
  # grantees, users are read-level grantees.

  has_many :edit_permissions, -> { where(level: :edit) }, as: :grantable, class_name: 'Permission', autosave: true
  has_many :admins, through: :edit_permissions, validate: true, source: :user, autosave: true

  has_many :read_permissions, -> { where(level: :read) }, as: :grantable, class_name: 'Permission', autosave: true
  has_many :users, through: :read_permissions, validate: true, source: :user, autosave: true

  # require presence of these three fields
  validates :identifier,
            presence: true,
            uniqueness: { case_sensitive: false },
            format: { with: /\A[a-zA-Z0-9_]*\z/, message: "error - only letters and numbers and '_' allowed" },
            length: { in: 3..10 }
  # Enforce uppercase identifiers on create only, so every create path (web form and spreadsheet
  # importer) is covered. Legacy mixed-case collections must remain editable, so this is not run on update.
  validates :identifier, format: { with: /\A[A-Z0-9_]*\z/, message: "error - must be uppercase, only A-Z, 0-9 and '_' allowed" }, on: :create
  validates :title, presence: true, length: { maximum: 255 }

  validates :north_limit, numericality: { greater_than_or_equal_to: -90, less_then_or_equal_to: 90 }, allow_nil: true
  validates :south_limit, numericality: { greater_than_or_equal_to: -90, less_then_or_equal_to: 90 }, allow_nil: true
  validates :west_limit, numericality: { greater_than_or_equal_to: -180, less_then_or_equal_to: 180 }, allow_nil: true
  validates :east_limit, numericality: { greater_than_or_equal_to: -180, less_then_or_equal_to: 180 }, allow_nil: true

  # Set some defaults
  attribute :has_deposit_form, :boolean, default: false

  bulk = [
    :bulk_edit_append_title, :bulk_edit_append_description, :bulk_edit_append_region,
    :bulk_edit_append_access_narrative, :bulk_edit_append_metadata_source,
    :bulk_edit_append_orthographic_notes, :bulk_edit_append_media, :bulk_edit_append_comments,
    :bulk_edit_append_tape_location, # :bulk_edit_append_grant_identifier,
    :bulk_edit_append_country_ids, :bulk_edit_append_language_ids, :bulk_edit_append_admin_ids
  ]
  attr_reader(*bulk)

  attr_accessor :metadata

  paginates_per 10

  delegate :name, to: :university,        prefix: true, allow_nil: true
  delegate :name, to: :collector,         prefix: true, allow_nil: true
  delegate :sortname, to: :collector,     prefix: true, allow_nil: true
  delegate :name, to: :operator,          prefix: true, allow_nil: true
  delegate :name, to: :access_condition,  prefix: true, allow_nil: true
  delegate :name, to: :field_of_research, prefix: true, allow_nil: true

  before_save :check_complete
  before_save :propagate_collector
  after_save :update_catalog_metadata

  after_commit :reindex_items_if_private_changed, if: :saved_change_to_private?
  after_commit :reindex_essences_if_private_changed, if: :saved_change_to_private?
  after_commit :sync_essence_entities_privacy, if: :saved_change_to_private?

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
      collector_was = User.find_by(id: collector_id_was)
      if collector_was # Sometimes doesn't eixst anymore, is user was merged or deleted
        # we're removing one collection from the users's 'owned' collections
        collector_was.collector = (collector_was.owned_items.count + collector_was.owned_collections.count - 1).positive?
        collector_was.save
      end
    end

    collector.collector = true
    collector.save
  end

  def check_complete
    present = %i[
      identifier title description collector university
      north_limit south_limit east_limit west_limit field_of_research
    ]

    length = %i[languages countries]

    if present.all? { |method| public_send(method).present? } &&
       length.all? { |method| public_send(method).size.positive? } &&
       items.any? { |item| item.originated_on.present? }
      self.complete = true
    end
  end

  def funding_body_names
    # FIXME: for csv output - need to escape
    "\"#{grants.collect { |g| g.funding_body.name }.join(', ')}\""
  end

  def full_grant_identifier(grant)
    if grant.grant_identifier.blank?
      ''
    else
      "#{grant.funding_body&.key_prefix}#{grant.grant_identifier}"
    end
  end

  def update_catalog_metadata
    CatalogMetadataJob.enqueue_debounced(self, false)
  end

  searchkick geo_shape: [:bounds], locations: [:location], word_start: [:identifier], deep_paging: true,
             merge_mappings: true, mappings: { properties: Language::SEARCH_MAPPINGS }

  def self.sortable_columns
    %w[identifier title collector_sortname university_name created_at updated_at languages countries]
  end

  # Map identifier sort fields to their case-insensitive (lowercased) index counterparts so
  # collection ordering is case-insensitive. Other fields sort on themselves.
  SORT_FIELD_OVERRIDES = { 'identifier' => 'identifier_sort', 'full_identifier' => 'full_identifier_sort' }.freeze

  def self.search_sort_field(field)
    SORT_FIELD_OVERRIDES.fetch(field, field)
  end

  def self.search_includes
    [:collector, :countries, :languages, :university, :admins, :users, items: [:admins, :users]]
  end

  # Search only ever answers "can this person read this?", so visibility collapses to a single
  # deduped union of everyone-who-can-read (see access_user_ids in search_data). This mirrors the
  # Collection :read grants in app/models/ability.rb - keep the two in step. The consistency is
  # pinned by spec/requests/search_authorisation_consistency_spec.rb.
  def self.search_user_fields
    %i[access_user_ids]
  end

  def self.search_agg_fields
    %i[languages countries collector_name encodingFormat entity_type]
  end

  def self.search_text_fields
    %i[identifier title description access_narrative region metadata_source orthographic_notes media comments tape_location]
  end

  def self.search_filter_fields
    %i[
      complete private created_at updated_at deposit_form_received
      collector_id operator_id university_id country_ids language_ids admin_ids access_condition_id field_of_research_id funding_body_id
      title_blank description_blank access_narrative_blank region_blank metadata_source_blank orthographic_notes_blank
      media_blank comments_blank tape_location_blank grant_identifier_blank
      created_at_blank updated_at_blank
    ]
  end

  def self.search_date_fields
    %i[created_at updated_at]
  end

  def self.search_staff_fields
    %i[comments]
  end

  def self.search_highlight_fields
    %i[title description]
  end
  scope :search_import, lambda {
                          includes(:university, :collector, :operator, :field_of_research, :languages, :countries, :admins, :users, :grants,
                                   :access_condition, :content_languages, :essences, :data_categories, :data_types, :discourse_types,
                                   items: %i[admins users])
                        }

  def search_data
    # Computed once and reused for both the admin_ids facet field and the access_user_ids union below.
    admin_ids = admins.map(&:id)

    data = {
      # Extra things for basic full text search
      entity_type: 'Collection',
      university_name:,
      collector_name:,
      collector_sortname:,
      operator_name:,
      field_of_research: field_of_research_name,
      languages: languages.map(&:label).uniq,
      languages_with_code: content_languages.map(&:label).uniq,
      **Language.search_data(content_languages, labelled: languages + content_languages),
      countries: country_names,
      data_categories: data_categories.map(&:name),
      data_types: data_types.map(&:name),
      discourse_type_name: discourse_types.map(&:name),

      # Oni
      encodingFormat: essences.map(&:mimetype).uniq,
      rootCollection: identifier,
      root_collection_label: facet_label,

      # Full text plus advanced search
      identifier:,
      full_identifier:,

      # Sort values for keyword fields. identifier_sort/full_identifier_sort use a number-aware key
      # (downcased + zero-padded numeric runs) so e.g. AA2 sorts before AA10; title_sort is plain
      # downcased prose. identifier_sort is Collection-only; title_sort and full_identifier_sort are
      # mapped across all three indices for cross-index Oni search sorting.
      identifier_sort: self.class.natural_sort_key(identifier),
      full_identifier_sort: self.class.natural_sort_key(full_identifier),
      title_sort: title&.downcase,
      title:,
      description:,
      access_narrative:,
      region:,
      metadata_source:,
      orthographic_notes:,
      media:,
      comments:,
      tape_location:,

      complete:,
      private:,

      # Link models for dropdowns and aggs
      collector_id:,
      operator_id:,
      university_id:,
      country_ids: countries.map(&:id).uniq,
      language_ids: languages.map(&:id).uniq,
      # admin_ids survives as the advanced-search "Edit access" facet (see search_filter_fields).
      admin_ids: admin_ids.uniq,
      # Read-visibility union: collection editors + read-grantees + every item's editors + read-grantees
      # (preserving "member of any item => can read the collection"). Consumed by HasSearch#visibility_clauses.
      access_user_ids: (admin_ids + users.map(&:id) + items.flat_map(&:admin_ids) + items.flat_map(&:user_ids)).uniq,
      access_condition_id:,
      field_of_research_id:,
      funding_body_id: grants.map(&:funding_body_id).uniq,
      deposit_form_received:,
      # We don't have this for items so let's use collection created_at
      originated_on: created_at.to_date,

      # Oni
      access_condition_name: access_condition&.name,

      created_at: created_at.to_date,
      updated_at: updated_at.to_date
    }

    if coordinates?
      data[:location] = { lon: center_coordinate(0)[:lng], lat: center_coordinate(0)[:lat] }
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
      title description
      access_narrative region metadata_source orthographic_notes media comments tape_location
      created_at updated_at
    ]
    blank_fields.each do |field|
      data["#{field}_blank"] = public_send(field).blank?
    end

    data
  end

  def to_param
    identifier
  end

  def full_identifier
    identifier
  end

  def xml_key
    "paradisec.org.au/collection/#{identifier}"
  end

  def citation
    cite = ActiveSupport::SafeBuffer.new
    cite << "#{collector.name} (collector)" if collector
    cite << ", #{items.map(&:originated_on).compact.min.try(:year)}"
    cite << '. ' unless cite.empty?
    cite << content_tag(:i, title)
    cite << '. '
    cite << "Collection #{identifier} at catalog.paradisec.org.au "
    cite << "[#{access_class.capitalize} Access]. "
    cite << (doi ? " https://dx.doi.org/#{doi}" : full_path)
    cite
  end

  def access_class
    AccessCondition.access_classification(access_condition)
  end

  # How the Oni rootCollection facet labels this collection.
  def facet_label
    "#{identifier} - #{title}"
  end

  def coordinates?
    (north_limit && north_limit != 0) ||
      (south_limit && south_limit != 0) ||
      (west_limit && west_limit != 0) ||
      (east_limit && east_limit != 0)
  end

  def center_coordinate(item_counts)
    return unless coordinates?

    {
      lat: (north_limit + south_limit) / 2,
      lng: center_longitude,
      title:,
      id: identifier,
      items: item_counts[id]
    }
  end

  def country_names
    countries.map(&:name).uniq.sort
  end

  def csv_countries
    countries.map(&:name).join(';')
  end

  def csv_languages
    languages.map(&:name).join(';')
  end

  def csv_full_grant_identifiers
    grants.map(&method(:full_grant_identifier)).join(';')
  end

  def oai_language
    languages.map(&:name).join(', ')
  end

  def self.map_oai_dc
    { language: :oai_language }
  end

  # OAI-MPH mappings for RIF-CS
  # TODO: should this be in a view of some sort, could we use HAML?
  # rubocop:disable Metrics/MethodLength,Metrics/BlockLength
  def to_rif
    xml = ::Builder::XmlMarkup.new
    xml.registryObjects OAI::Provider::Metadata::Rif.instance.header_specification do
      xml.registryObject 'group' => 'PARADISEC' do
        xml.key xml_key
        xml.originatingSource 'http://catalog.paradisec.org.au', 'type' => 'authoritative'

        xml.collection 'type' => 'collection', 'dateModified' => updated_at.xmlschema do
          xml.dates 'type' => 'dc.created' do
            xml.date created_at.xmlschema, 'type' => 'dateFrom', 'dateFormat' => 'W3CDTF'
          end
          xml.name 'type' => 'primary' do
            xml.namePart title
          end
          xml.description description, 'type' => 'brief'
          xml.rights do
            xml.accessRights access_condition_name
          end
          xml.identifier full_path, 'type' => 'uri'
          xml.location do
            xml.address do
              xml.electronic 'type' => 'url' do
                xml.value full_path
              end
              xml.physical 'type' => 'postalAddress' do
                address = 'PARADISEC Sydney Unit: Sydney Conservatorium of Music, Rm 3019, Building C41, '
                address += 'The University of Sydney, NSW, 2006, Phone +61 2 9351 1279. PARADISEC Melbourne Unit: '
                address += 'School of Languages and Linguistics, University of Melbourne, +61 2 8344 8952 | '
                address += 'PARADISEC Canberra Unit: College of Asia and the Pacific, The Australian National University, +61 2 6125 6115'
                xml.addressPart address, 'type' => 'text'
              end
            end
          end

          xml.relatedObject do
            xml.key collector.xml_key
            xml.relation 'type' => 'hasCollector' do
              xml.url collector.full_path
            end
          end

          xml.relatedObject do
            xml.key 'paradisec.org.au'
            xml.relation 'type' => 'isManagedBy' do
              xml.url 'http://catalog.paradisec.org.au'
            end
          end

          if university
            xml.relatedObject do
              if university.party_identifier
                xml.key university.party_identifier
                xml.relation 'type' => 'isOutputOf'
              else
                xml.key university.xml_key
                xml.relation 'type' => 'isOutputOf' do
                  xml.url university.full_path
                end
              end
            end
          end

          grants.each do |grant|
            xml.relatedObject do
              if grant.grant_identifier.present?
                xml.key full_grant_identifier(grant)
              else
                xml.key grant.funding_body.key_prefix
              end
              xml.relation 'type' => 'isOutputOf'
            end
          end

          languages.each do |language|
            xml.subject language.name, 'type' => 'local'
            xml.subject language.code, 'type' => 'iso639' if language.iso639_3?
          end

          xml.subject field_of_research.identifier, 'type' => 'anzsrc-for' if field_of_research

          xml.coverage do
            countries.each do |country|
              xml.spatial country.name, 'type' => 'text'
              xml.spatial country.code, 'type' => 'iso31661'
            end

            if north_limit != 0 || south_limit != 0 || west_limit != 0 || east_limit != 0
              xml.spatial "northlimit=#{north_limit}; southlimit=#{south_limit}; westlimit=#{west_limit}; eastLimit=#{east_limit};", 'type' => 'iso19139dcmiBox'
            end

            unless items.map(&:originated_on).compact.empty?
              xml.temporal do
                if items.map(&:originated_on).compact.min
                  xml.date items.map(&:originated_on).compact.min.xmlschema, 'type' => 'dateFrom', 'dateFormat' => 'W3CDTF'
                end
                if items.map(&:originated_on).compact.max
                  xml.date items.map(&:originated_on).compact.max.xmlschema, 'type' => 'dateTo', 'dateFormat' => 'W3CDTF'
                end
              end
            end
          end

          xml.citationInfo do
            xml.fullCitation ActionController::Base.helpers.strip_tags(citation), 'style' => 'APA'
          end

          languages.each do |language|
            xml.relatedInfo 'type' => 'website' do
              xml.identifier language.source_uri, 'type' => 'uri'
              xml.title "#{language.source_name} entry for #{language.name}"
            end
          end
        end
      end

      xml.registryObject 'group' => 'PARADISEC' do
        xml.key collector.xml_key
        xml.originatingSource 'http://catalog.paradisec.org.au', 'type' => 'authoritative'

        xml.party 'type' => 'person', 'dateModified' => updated_at.xmlschema do
          xml.identifier collector.full_path, 'type' => 'uri'
          xml.name 'type' => 'primary' do
            xml.namePart collector.first_name, 'type' => 'given'
            xml.namePart collector.last_name, 'type' => 'family'
          end
          xml.location do
            xml.address do
              xml.electronic 'type' => 'url' do
                xml.value collector.full_path
              end
            end
          end
          xml.relatedObject do
            xml.key 'paradisec.org.au'
            xml.relation 'type' => 'isParticipantIn'
          end
        end
      end

      if university && !university.party_identifier
        xml.registryObject 'group' => 'PARADISEC' do
          xml.key university.xml_key
          xml.originatingSource 'http://catalog.paradisec.org.au', 'type' => 'authoritative'

          xml.party 'type' => 'group', 'dateModified' => updated_at.xmlschema do
            xml.identifier university.full_path, 'type' => 'uri'
            xml.name 'type' => 'primary' do
              xml.namePart university.name, 'type' => 'primary'
            end
            xml.location do
              xml.address do
                xml.electronic 'type' => 'url' do
                  xml.value university.full_path
                end
                xml.physical 'type' => 'streetAddress' do
                  xml.addressPart university.name, 'type' => 'locationDescriptor'
                end
              end
            end
          end
        end
      end
    end
    xml.target!
  end
  # rubocop:enable Metrics/MethodLength,Metrics/BlockLength

  def as_geo_json(url)
    center = center_coordinate({})

    return nil unless center

    item = items.first
    if item
      date = item.originated_on.to_time if item.originated_on
      date ||= item.created_at
    else
      date = created_at
    end

    json = {
      type: 'Feature',
      geometry: {
        type: 'Point',
        coordinates: [center[:lng], center[:lat]]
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
    json[:properties][:languages] = languages.map(&:label).join(', ') unless languages.empty?
    json[:properties][:countries] = countries.map(&:name_with_code).join(', ') unless countries.empty?
    json[:properties][:license] = access_condition.name if access_condition
    json[:properties][:rights] = access_condition.name if access_condition

    json
  end

  def self.ransackable_attributes(_ = nil)
    %w[
      access_condition_id access_narrative collector_id comments complete created_at deposit_form_received
      description doi east_limit field_of_research_id id identifier media metadata_source north_limit
      operator_id orthographic_notes private region south_limit tape_location title university_id
      updated_at west_limit
    ]
  end

  private

  def reindex_items_if_private_changed
    items.reindex(mode: :async)
  end

  def reindex_essences_if_private_changed
    essences.reindex(mode: :async)
  end

  def sync_essence_entities_privacy
    items.includes(:essences).find_each do |item|
      computed_private = item.private? || private?
      Entity.where(entity_type: 'Essence', entity_id: item.essence_ids).update_all(private: computed_private)
    end
  end

  def entity_sync_attributes
    %i[title private created_at identifier]
  end

  def entity_attributes
    {
      entity: self,
      identifier:,
      member_of: nil,
      title:,
      originated_on: created_at&.to_date,
      media_types: essences.distinct.pluck(:mimetype).compact.sort.join(',').presence,
      private:,
      items_count: items.count,
      essences_count: essences.count
    }
  end
end
# rubocop:enable Metrics/ClassLength
