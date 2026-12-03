module Oni
  module AdvancedQuery
    # The parsed advanced query. with_field(name) gives every term in the node the field, which is
    # what a field group means: `name: (a OR b)` is `name: a OR name: b`.
    module Nodes
      module Operands
        def with_field(name) = with(operands: operands.map { |operand| operand.with_field(name) })
      end

      Or = Data.define(:operands) { include Operands }
      And = Data.define(:operands) { include Operands }

      Not = Data.define(:operand) do
        def with_field(name) = with(operand: operand.with_field(name))
      end

      # field is nil for a term with no field; phrase means the words must be together, in order.
      Term = Data.define(:field, :text, :phrase) do
        def with_field(name) = with(field: name)
      end
    end
  end
end
