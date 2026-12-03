module HasBoundaries
  extend ActiveSupport::Concern

  Boundaries = Data.define(:north_limit, :south_limit, :west_limit, :east_limit)

  included do
    validate :extent_not_swapped

    def boundaries
      return unless has_all_boundaries?
      Boundaries.new(north_limit:, south_limit:, west_limit:, east_limit:)
    end

    # A limit of zero is a real edge — the equator and the prime meridian — and Rails reads a zero
    # float as blank, so a missing limit is asked for as nil rather than with `north_limit?`.
    def has_all_boundaries?
      limits.none?(&:nil?)
    end

    def has_no_boundaries?
      limits.all?(&:nil?)
    end

    def limits
      [north_limit, south_limit, west_limit, east_limit]
    end

    # An extent with east west of west crosses the antimeridian, so its centre is found going east
    # from west and brought back into [-180, 180].
    def center_longitude
      return (west_limit + east_limit) / 2 unless east_limit < west_limit

      center = ((east_limit + 360 + west_limit) / 2.0) % 360
      center > 180 ? center - 360 : center
    end

    private

    # A genuine antimeridian crossing has a non-positive east edge, so east < west
    # with both edges positive can only be a swapped extent.
    def extent_not_swapped
      return unless west_limit && east_limit
      return unless east_limit < west_limit && east_limit > 0

      errors.add(:east_limit, 'is west of the west limit — the extent is swapped')
    end
  end
end
