module Oni
  class SearchValidator
    include ActiveModel::Validations

    SORTS = [Oni::SearchCapabilities::RELEVANCE_SORT, *Oni::SearchCapabilities::SEARCH_SORT_FIELDS.keys].freeze
    ORDER_FIELDS = %w[asc desc].freeze

    ATTRIBUTES = %i[search_type query filters facet_size bounding_box geohash_precision limit offset order sort].freeze
    attr_accessor(*ATTRIBUTES)

    validate :validate_filters
    validate :validate_facet_size
    validate :validate_bounding_box
    validate :validate_entity_type_filter
    validates :geohash_precision, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 12 }, allow_nil: true

    validates :order, inclusion: { in: ORDER_FIELDS, message: '%{value} is not a valid order' }, allow_nil: true
    validates :sort, inclusion: { in: SORTS, message: '%{value} is not a valid sort field' }, allow_nil: true
    validates :limit, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 1000 }, allow_nil: true
    validates :offset, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
    validates :query, length: { maximum: Oni::AdvancedQuery::Parser::MAX_LENGTH }, if: -> { search_type == 'advanced' }
    validates :search_type, inclusion: { in: Oni::SearchCapabilities::SEARCH_TYPES.keys, message: '%{value} is not a valid searchType' }, allow_nil: true

    def initialize(params)
      permitted = ATTRIBUTES.map { | attr| attr.to_s.camelize(:lower).to_sym }
      bounding_box = { topRight: {}, bottomLeft: {} }
      object_params = params.permit(permitted, boundingBox: bounding_box)

      # Filter keys are validated against the /capabilities declaration rather than permitted:
      # the spec requires undeclared keys to be rejected with a 400, not silently dropped.
      # The plain-Hash conversion matters: HashWithIndifferentAccess would coerce the symbol
      # operator keys (:gte, :_and) the controller builds back into strings Searchkick ignores.
      raw_filters = params[:filters]
      @filters = raw_filters.respond_to?(:to_unsafe_h) ? raw_filters.to_unsafe_h.to_h : raw_filters
      raw_facet_size = params[:facetSize]
      @facet_size = raw_facet_size.respond_to?(:to_unsafe_h) ? raw_facet_size.to_unsafe_h.to_h : raw_facet_size

      object_params.each do |key, value|
        snake_key = key.to_s.underscore

        if %w[limit offset].include?(snake_key)
          value = value.to_i if value.present?
        end

        send("#{snake_key}=", value) if respond_to?("#{snake_key}=")
      end

      @search_type ||= 'basic'
      @query = @query.to_s.strip
      @filters ||= {}
      @facet_size ||= {}
      @limit ||= 1000
      @offset ||= 0
      @order ||= 'asc'
      @sort ||= Oni::SearchCapabilities::RELEVANCE_SORT
    end


    private

    def validate_filters
      return if filters.nil?

      unless filters.is_a?(Hash)
        errors.add(:filters, 'must be an object')
        return
      end

      filters.each do |key, value|
        declaration = Oni::SearchCapabilities::FILTERS[key]
        unless declaration
          errors.add(:filters, "'#{key}' is not a filter declared in /capabilities")
          next
        end

        case value
        when Array
          validate_filter_array(key, value, declaration)
        when Hash
          validate_filter_range(key, value, declaration)
        else
          errors.add(:filters, "value for '#{key}' must be an array or a range object")
        end
      end
    end

    def validate_facet_size
      unless facet_size.is_a?(Hash)
        errors.add(:facet_size, 'must be an object')
        return
      end

      max = Oni::SearchCapabilities::FACET_SIZE[:max]
      facet_size.each do |key, size|
        unless Oni::SearchCapabilities::STRING_FACETS.include?(key)
          errors.add(:facet_size, "'#{key}' is not a string facet declared in /capabilities")
          next
        end

        errors.add(:facet_size, "size for '#{key}' must be an integer from 1 to #{max}") unless size.is_a?(Integer) && size.between?(1, max)
      end
    end

    # An array is either exact terms (valid for any filter type) or - for date and number
    # filters - range objects ORed together. The spec forbids mixing the two in one array.
    def validate_filter_array(key, values, declaration)
      ranges, terms = values.partition { |item| item.is_a?(Hash) }

      if ranges.any? && terms.any?
        errors.add(:filters, "values in '#{key}' must not mix exact terms and range objects")
        return
      end

      if ranges.any?
        ranges.each { |range| validate_filter_range(key, range, declaration) }
        return
      end

      validate_filter_values(key, values, declaration)
    end

    def validate_filter_values(key, values, declaration)
      values.each do |item|
        unless item.is_a?(String)
          errors.add(:filters, "all values in '#{key}' must be strings")
          next
        end

        # Exact terms on a date filter go to OpenSearch as dates; rejecting an unparseable one
        # here turns a query_shard_exception into a 400. Catches the retired legacy Oni
        # 'YYYY-MM-DDTHH:MM:SS.sssZ TO ...' range strings, which are no longer accepted.
        if declaration[:type] == 'date' && !parseable_date?(item)
          errors.add(:filters, "value '#{item}' in '#{key}' must be an ISO 8601 date")
        end
      end
    end

    def validate_filter_range(key, range, declaration)
      unless Oni::SearchCapabilities::RANGE_TYPES.include?(declaration[:type])
        errors.add(:filters, "'#{key}' is a #{declaration[:type]} filter and does not accept a range object")
        return
      end

      bounds = range.slice('gte', 'lte')
      if bounds.empty? || bounds.size != range.size
        errors.add(:filters, "range for '#{key}' must contain at least one of gte and lte, and nothing else")
        return
      end

      bounds.each_value do |bound|
        valid = declaration[:type] == 'date' ? bound.is_a?(String) && parseable_date?(bound) : bound.is_a?(Numeric)
        errors.add(:filters, "range bounds for '#{key}' must be #{declaration[:type] == 'date' ? 'ISO 8601 date strings' : 'numbers'}") unless valid
      end
    end

    def parseable_date?(value)
      Date.iso8601(value)
      true
    rescue ArgumentError, TypeError
      false
    end

    def validate_bounding_box
      if bounding_box.nil?
        errors.add(:geohash_precision, 'requires a boundingBox') if geohash_precision
        return
      end

      unless bounding_box.key?('topRight') && bounding_box.key?('bottomLeft')
        errors.add(:boundingBox, 'must have topRight and bottomLeft keys')
        return
      end

      %w[topRight bottomLeft].each do |corner|
        point = bounding_box[corner]
        unless point.key?('lat') && point.key?('lng')
          errors.add(:boundingBox, "#{corner} must have lat and lng keys")
          next
        end

        lat = point['lat']
        lng = point['lng']
        unless lat.is_a?(Numeric) && lat.between?(-90, 90)
          errors.add(:boundingBox, "#{corner}.lat must be a number between -90 and 90")
        end
        unless lng.is_a?(Numeric) && lng.between?(-180, 180)
          errors.add(:boundingBox, "#{corner}.lng must be a number between -180 and 180")
        end
      end

      return if errors.any?

      if bounding_box['topRight']['lat'] == bounding_box['bottomLeft']['lat'] ||
         bounding_box['topRight']['lng'] == bounding_box['bottomLeft']['lng']
        errors.add(:boundingBox, 'topRight and bottomLeft must not have identical lat or lng values')
      end

      return unless bounding_box['bottomLeft']['lat'] > bounding_box['topRight']['lat']

      errors.add(:boundingBox, 'bottomLeft.lat must not be greater than topRight.lat')
    end

    def validate_entity_type_filter
      return unless filters.is_a?(Hash) && filters.key?('entity_type')

      entity_types = filters['entity_type']
      return unless entity_types.is_a?(Array)

      allowed = Oni::EntityType::INTERNAL_TYPES + Oni::EntityType::PUBLIC_TYPES + Oni::EntityType::PCDM_TYPES
      entity_types.each do |value|
        next unless value.is_a?(String)

        unless allowed.include?(value)
          errors.add(:filters, "'#{value}' is not a valid entity_type")
        end
      end
    end
  end
end
