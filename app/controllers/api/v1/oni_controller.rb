module Api
  module V1
    class OniController < ApiController
      skip_before_action :enforce_terms_acceptance, only: %i[capabilities entities entity metadata search]

      rescue_from ActiveRecord::RecordNotFound do |exception|
        message = exception.message == 'ActiveRecord::RecordNotFound' ? 'The requested entity was not found' : exception.message
        render_api_error('NOT_FOUND', message, :not_found)
      end

      rescue_from CanCan::AccessDenied do
        if current_user
          render_api_error('FORBIDDEN', 'You do not have permission to access this resource', :forbidden)
        else
          render_api_error('UNAUTHORIZED', 'Authentication is required to access this resource', :unauthorized)
        end
      end

      # One source of truth for search highlight markup: the top-level highlight and the nested
      # segment inner-hit highlights must render identically for the frontend <mark> styling.
      HIGHLIGHT_TAG = '<mark class="font-bold">'
      HIGHLIGHT_END_TAG = '</mark>'

      def capabilities
      end

      def entities # rubocop:disable Metrics/MethodLength
        query = Oni::ObjectsValidator.new(params)

        unless query.valid?
          render_validation_error(query)

          return
        end

        entities = Entity.accessible_by(current_ability)

        if query.member_of
          md = query.member_of.match(repository_collection_url(collection_identifier: '(.*)'))
          entity_type = 'Item' if md

          unless entity_type
            md = query.member_of.match(repository_collection_url(collection_identifier: '(.*)', item_identifier: '(.*)'))
            entity_type = 'Essence' if md
          end

          unless md
            render_api_error('VALIDATION_ERROR', 'Invalid memberOf parameter', :bad_request)
            return
          end

          entities = entities.where(member_of: md[1].sub('/', '-'), entity_type:)
        end

        internal_type = Oni::EntityType.from_pcdm(query.entity_type)
        if internal_type
          entities = if internal_type == 'Collection' && query.member_of
            # NOTE: We don't have collections of collections so we craft a query that will return nothing
            Entity.none
          else
            entities.where(entity_type: internal_type)
          end
        end

        entities = entities.where.not(entity_type: 'Essence') if essence_terms_required?

        @essence_terms_required = essence_terms_required?

        @total = entities.count

        sort_column = Oni::SearchCapabilities::ENTITIES_SORT_COLUMNS.fetch(query.sort)
        @entities = entities
          .order(sort_column => query.order, id: query.order)
          .offset(query.offset)
          .limit(query.limit)
          .includes(entity: [:access_condition, :languages, :content_languages, :collection, :essences])
          .load

        # Preload associations needed for CanCan permission checks to avoid N+1 queries
        # when the view calls can?(:read, essence) for each entity
        items = @entities.filter_map { |e| e.entity if e.entity_type == 'Item' }
        if items.any?
          ActiveRecord::Associations::Preloader.new(
            records: items,
            associations: [:item_permissions, :access_condition, { collection: :collection_permissions }]
          ).call
        end

        # For Collection entities, the view checks can?(:read, items.first.essences.first)
        # so we need to preload items and their permission associations
        collections = @entities.filter_map { |e| e.entity if e.entity_type == 'Collection' }
        if collections.any?
          ActiveRecord::Associations::Preloader.new(
            records: collections,
            associations: [:collection_permissions, { items: [:essences, :item_permissions, :access_condition] }]
          ).call
        end
      end

      def entity
        unless params[:id]
          render_api_error('VALIDATION_ERROR', 'id is required', :bad_request)

          return
        end

        @essence_terms_required = essence_terms_required?

        if check_for_essence
          raise ActiveRecord::RecordNotFound if essence_terms_required?
          @entity = @data.entity
        elsif check_for_item
          @entity = @data.entity
        elsif check_for_collection
          @entity = @data.entity
        else
          raise ActiveRecord::RecordNotFound
        end
      end

      def metadata
        unless params[:id]
          render_api_error('VALIDATION_ERROR', 'id is required', :bad_request)

          return
        end

        @admin_ro_crate = false

        @essence_terms_required = essence_terms_required?

        if check_for_essence
          raise ActiveRecord::RecordNotFound if essence_terms_required?
          render 'object_meta_essence'

          return
        end

        if check_for_item
          render 'object_meta_item'

          return
        end

        if check_for_collection
          render 'object_meta_collection'

          return
        end


        raise ActiveRecord::RecordNotFound
      end

      def files
        query = Oni::FilesValidator.new(params)

        unless query.valid?
          render_validation_error(query)

          return
        end

        sort = case query.sort
        when 'id' then 'entity_id'
        when 'name' then 'title'
        else query.sort
        end

        files = Entity.accessible_by(current_ability).where(entity_type: 'Essence')

        if query.member_of
          md = query.member_of.match(repository_collection_url(collection_identifier: '(.*)'))

          unless md
            render_api_error('VALIDATION_ERROR', 'Invalid memberOf parameter', :bad_request)
            return
          end

          files = files.where(member_of: md[1].sub('/', '-'))
        end

        @total = files.count

        # Every row here is an Essence entity. The view walks essence.item and essence.collection
        # (delegated to item.collection) and calls can?(:read, essence), which checks the item's
        # access_condition plus item/collection permission grants. Preload all of it to avoid the
        # per-essence item/collection N+1 (NABU-MZ) and the latent permission-check N+1.
        @entities = files
          .order("#{sort} #{query.order}")
          .offset(query.offset)
          .limit(query.limit)
          .includes(entity: { item: [:access_condition, :item_permissions, { collection: :collection_permissions }] })
          .load
      end

      def file
        unless params[:id]
          render json: { error: 'id is required' }, status: :bad_request

          return
        end

        as_attachment = params[:disposition] == 'attachment'
        filename = params[:filename]

        ## Only items have files
        raise ActiveRecord::RecordNotFound unless check_for_essence

        if !current_user&.admin? && @data.is_archived?
          render_api_error('FORBIDDEN', 'This file is archived and can only be accessed by admins', :forbidden)

          return
        end

        location = Nabu::Catalog.instance.essence_url(@data, as_attachment:, filename:)
        raise ActiveRecord::RecordNotFound, 'Essence file not found' unless location

        Download.create!(user: current_user, essence: @data) if as_attachment

        if params[:noRedirect] === 'true'
          render json: { location: }
        else
          redirect_to location, allow_other_host: true
        end
      end

      def announcements
        @announcements = AdminMessage.active.order(start_at: :desc)
      end

      def search
        query = Oni::SearchValidator.new(params)

        unless query.valid?
          render_validation_error(query)

          return
        end

        if query.search_type == 'advanced'
          @advanced_query = Oni::AdvancedQuery::Parser.parse(query.query)
          return render_validation_error(@advanced_query.violations, status: :unprocessable_content) unless @advanced_query.valid?
        end

        @essence_terms_required = essence_terms_required?

        filters = transform_filters(query.filters)

        perms = []
        unless current_user&.admin?
          perms << { private: false }
          # Collection, Item and Essence documents all carry a single deduped access_user_ids union
          # (the full read-visibility set), so one clause covers every entity type in this cross-index
          # search. Mirrors HasSearch#visibility_clauses.
          perms << { access_user_ids: current_user.id } if current_user
        end

        where = {
          _and: [
            filters,
            perms.empty? ? {} : { _or: perms }
          ]
        }

        if query.bounding_box
          where[:location] = {
            top_right: { lat: query.bounding_box[:topRight][:lat], lon: query.bounding_box[:topRight][:lng] },
            bottom_left: { lat: query.bounding_box[:bottomLeft][:lat], lon: query.bounding_box[:bottomLeft][:lng] }
          }
        end

        @facets = Oni::Facets.new(query.facet_size, collection_id: ->(identifier) { repository_collection_url(collection_identifier: identifier) })

        body_aggs = @facets.body_aggs
        if query.geohash_precision
          body_aggs = body_aggs.merge(location: { geohash_grid: { precision: query.geohash_precision, field: 'location' } })
        end
        body_options = { track_total_hits: true, aggs: body_aggs }

        #  TODO use new search DSL
        params = {
          models: [Collection, Item, Essence],
          model_includes: {
            Collection => [:languages, :access_condition, :entity, items: :essences],
            Item => [:content_languages, :access_condition, :collection, :entity],
            Essence => [{ item: [:collection, :content_languages, :access_condition] }, :entity]
          },
          limit: query.limit,
          offset: query.offset,
          order: search_order(query),
          where:,
          aggs: @facets.searchkick_aggs,
          body_options:,
          highlight: { tag: HIGHLIGHT_TAG }
        }

        @search = if query.search_type == 'advanced'
          advanced_search(query, params)
        else
          basic_search(query, params)
        end
      end

      private

      # The translated query decides what matches. Segment matches are fetched by a separate,
      # always-true clause: one nested inner_hits per query, as OpenSearch rejects duplicate names.
      def advanced_search(_query, search_options)
        tree = @advanced_query.tree
        translator = Oni::AdvancedQuery::Translator.new

        Searchkick.search('*', **search_options) do |payload|
          next if tree.nil?

          must = [translator.translate(tree)]
          segments_query = translator.segments_query(tree)
          must << with_segments_clause({ match_all: {} }, segments_query) if segments_query
          payload[:query][:bool][:must] = must
        end
      end

      # Every word must appear somewhere in the Entity; a double-quoted run must appear as a phrase.
      # An unpaired double quote is ignored. Built here rather than by Searchkick, whose term handling
      # adds fuzzy matching, needs every word in one field, and treats '*' as match-all.
      def basic_search(query, search_options)
        words, phrases = basic_query_terms(query.query)
        match_all = words.empty? && phrases.empty?

        search = Searchkick.search('*', **search_options) do |payload|
          next if match_all

          payload[:query][:bool][:must] = with_segments_clause(
            basic_text_clause(words, phrases, ['*.analyzed']),
            basic_text_clause(words, phrases, ['segments.text.analyzed'])
          )
        end

        search.indices_boost(Collection => 10, Item => 5, Essence => 1)
      end

      def basic_query_terms(text)
        tokens = text.scan(/"([^"]*)"|([^\s"]+)/)
        phrases = tokens.filter_map { |phrase, _word| phrase&.strip.presence }
        words = tokens.filter_map { |_phrase, word| word }

        [words, phrases]
      end

      def basic_text_clause(words, phrases, fields)
        clauses = phrases.map { |phrase| { multi_match: { query: phrase, type: 'phrase', fields:, analyzer: 'searchkick_search2' } } }
        if words.any?
          clauses << { multi_match: { query: words.join(' '), type: 'cross_fields', fields:, operator: 'and', analyzer: 'searchkick_search2' } }
        end

        { bool: { must: clauses } }
      end

      # Extracted content for structured essences (PDF pages, ELAN annotations) lives in the
      # nested segments field, out of reach of the top-level text query, so segment matches need
      # their own nested clause OR-ed alongside it. ignore_unmapped keeps the Collection/Item legs
      # of the cross-index search working (only Essence maps segments), and inner_hits surfaces
      # the top matching segments - locations plus highlights - for searchExtra.segments.
      def with_segments_clause(text_clause, segment_query)
        {
          bool: {
            should: [
              text_clause,
              {
                nested: {
                  path: 'segments',
                  ignore_unmapped: true,
                  score_mode: 'max',
                  query: segment_query,
                  inner_hits: {
                    size: 5,
                    _source: %w[segments.type segments.page segments.tier segments.start_ms segments.end_ms],
                    highlight: {
                      pre_tags: [HIGHLIGHT_TAG],
                      post_tags: [HIGHLIGHT_END_TAG],
                      fields: { 'segments.text' => {}, 'segments.text.analyzed' => {} }
                    }
                  }
                }
              }
            ],
            minimum_should_match: 1
          }
        }
      end

      # relevance ignores order: best match first is the only useful relevance order.
      def search_order(query)
        tie_breaker = Oni::SearchCapabilities::SORT_TIE_BREAKER
        return [{ _score: 'desc' }, sort_clause(tie_breaker, 'asc')] if query.sort == Oni::SearchCapabilities::RELEVANCE_SORT

        [sort_clause(Oni::SearchCapabilities::SEARCH_SORT_FIELDS.fetch(query.sort), query.order), sort_clause(tie_breaker, query.order)]
      end

      # unmapped_type: an index with no records yet has no mapping for the field.
      def sort_clause(sort, order)
        { sort[:field] => { order:, unmapped_type: sort[:type] } }
      end

      # Overrides ApiController's version so the 403 uses the spec's error envelope.
      def enforce_terms_acceptance
        return unless current_user
        return if current_user.admin? || current_user.contact_only? || current_user.terms_accepted?

        render_api_error('FORBIDDEN', 'You must accept the terms and conditions', :forbidden)
      end

      def essence_terms_required?
        return false unless current_user
        return false if current_user.admin? || current_user.terms_accepted?

        true
      end

      # Renames the public filter keys to their index fields and turns the spec's range syntax
      # into Searchkick clauses. A date or number filter value is a single FilterRange, a
      # non-empty array of them matched as an OR, or an array of exact terms; the validator has
      # already rejected everything else, including arrays mixing terms and ranges.
      def transform_filters(filters)
        f = filters.dup

        if f['entity_type'].is_a?(Array)
          f['entity_type'] = f['entity_type'].map { |v| Oni::EntityType.normalise(v) }
        end

        if f['rootCollection'].is_a?(Array)
          prefix = repository_collection_url(collection_identifier: 'x').delete_suffix('x')
          f['rootCollection'] = f['rootCollection'].map { |id| id.delete_prefix(prefix) }
        end

        Oni::SearchCapabilities::FILTERS.each do |key, declaration|
          next if Oni::SearchCapabilities::RANGE_FILTERS.key?(key) || !declaration[:index_field] || !f.key?(key)

          f[declaration[:index_field]] = f.delete(key)
        end

        and_clauses = []

        Oni::SearchCapabilities::RANGE_FILTERS.each do |key, field|
          next unless f.key?(key)

          value = f.delete(key)
          ranges = Array.wrap(value).filter_map { |item| range_bounds(item) if item.is_a?(Hash) }

          case ranges.size
          when 0 then f[field] = value
          when 1 then f[field] = ranges.first
          else and_clauses << { _or: ranges.map { |range| { field => range } } }
          end
        end

        f[:_and] = and_clauses if and_clauses.any?

        f
      end

      # Bounds pass through exactly as the client sent them. OpenSearch rounds a date-only bound
      # to cover the whole day, so lte '1965-12-31' includes an entity stamped 1965-12-31T14:30;
      # expanding it to an explicit timestamp here would silently drop that last day.
      def range_bounds(range)
        bounds = {}
        bounds[:gte] = range['gte'] if range.key?('gte')
        bounds[:lte] = range['lte'] if range.key?('lte')
        bounds.presence
      end

      # source: a validator (its errors become violations) or an array of Oni::Violation.
      def render_validation_error(source, status: :bad_request)
        if source.respond_to?(:errors)
          violations = violations_from(source.errors)
          message = source.errors.full_messages.join('; ')
        else
          violations = Array(source)
          message = violations.map(&:full_message).join('; ')
        end

        error = { code: 'VALIDATION_ERROR', message:, details: { violations: violations.map(&:to_h) }, requestId: request.request_id }
        render json: { error: }, status:
      end

      def violations_from(errors)
        errors.map { |error| Oni::Violation.new(field: error.attribute.to_s.camelize(:lower), message: error.message) }
      end

      def render_api_error(code, message, status)
        render json: { error: { code:, message:, requestId: request.request_id } }, status:
      end

      def check_for_essence
        md = params[:id].match(repository_essence_url(collection_identifier: '(.*)', item_identifier: '(.*)', essence_filename: '(.*)'))
        return false unless md

        @collection = Collection.find_by(identifier: md[1])
        return false unless @collection

        @item = @collection.items
          .includes(:content_languages, :subject_languages, item_agents: %i[agent_role user]).find_by(identifier: md[2])
        return false unless @item

        @data = @item.essences.find_by(filename: md[3])

        return false unless @data

        authorize! :read, @data

        true
      end

      def check_for_item
        md = params[:id].match(repository_item_url(collection_identifier: '(.*)', item_identifier: '(.*)'))
        return false unless md

        @collection = Collection.find_by(identifier: md[1])
        return false unless @collection

        @data = @collection.items
          .includes(:content_languages, :subject_languages, item_agents: %i[agent_role user]).find_by(identifier: md[2])
        return false unless @data

        authorize! :read, @data

        true
      end

      def check_for_collection
        md = params[:id].match(repository_collection_url(collection_identifier: '(.*)'))
        return false unless md

        @data = Collection.find_by(identifier: md[1])
        return false unless @data

        authorize! :read, @data

        @is_item = false

        true
      end
    end
  end
end
