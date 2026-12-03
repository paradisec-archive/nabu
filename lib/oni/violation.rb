module Oni
  # One entry in a ValidationError's details.violations; position is a 0-based code-point offset into value.
  Violation = Data.define(:field, :message, :value, :position) do
    def initialize(field:, message:, value: nil, position: nil) = super

    def to_h = super.compact

    def full_message = position ? "Invalid #{field} at position #{position}: #{message}" : message
  end
end
