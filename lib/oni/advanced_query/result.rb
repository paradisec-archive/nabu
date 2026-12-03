module Oni
  module AdvancedQuery
    # tree is nil for a blank query, which matches everything.
    Result = Data.define(:tree, :violations) do
      def valid? = violations.empty?
    end
  end
end
