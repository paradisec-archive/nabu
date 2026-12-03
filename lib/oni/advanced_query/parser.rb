require 'parslet'

module Oni
  module AdvancedQuery
    # The RO-Crate API 0.5.0 advanced search grammar. Precedence is NOT, then AND, then OR; operators
    # are uppercase only; inside a field group (`name: (a OR b)`) a term can't name another field.
    class Parser < Parslet::Parser
      # Parslet recurses once per bracket and NOT, so deep nesting would exhaust the stack.
      MAX_DEPTH = 32
      MAX_LENGTH = 2000

      rule(:space) { match('\s').repeat(1) }
      rule(:space?) { space.maybe }

      rule(:word_char) { match(Lexer::WORD_CHAR) }
      rule(:field_marker) { space? >> str(':') }
      rule(:operator) { keyword('AND') | keyword('OR') | keyword('NOT') }

      rule(:word) { operator.absent? >> word_char.repeat(1) >> field_marker.absent? }
      rule(:words) { (word >> (space >> word).repeat).as(:words) }
      rule(:phrase) { str('"') >> ((str('\\') >> match('["\\\\]')) | match('[^"]')).repeat.as(:phrase) >> str('"') }
      rule(:value) { phrase | words }

      rule(:field_name) { operator.absent? >> word_char.repeat(1) }
      rule(:field_term) { field_name.as(:field) >> field_marker >> space? >> (bracketed(group_or).as(:group) | value.as(:value)) }

      rule(:query) { space? >> or_expr >> space? }
      rule(:or_expr) { binary(and_expr, 'OR', :or) }
      rule(:and_expr) { binary(not_expr, 'AND', :and) }
      rule(:not_expr) { negation(not_expr) | bracketed(or_expr) | field_term | value.as(:value) }

      rule(:group_or) { binary(group_and, 'OR', :or) }
      rule(:group_and) { binary(group_not, 'AND', :and) }
      rule(:group_not) { negation(group_not) | bracketed(group_or) | value.as(:value) }

      root(:query)

      class Transform < Parslet::Transform
        rule(words: simple(:text)) { Nodes::Term.new(field: nil, text: text.to_s, phrase: false) }
        rule(phrase: simple(:text)) { Nodes::Term.new(field: nil, text: text.to_s.gsub(/\\(["\\])/, '\1'), phrase: true) }
        rule(phrase: sequence(:empty)) { Nodes::Term.new(field: nil, text: '', phrase: true) }
        rule(value: simple(:term)) { term }
        rule(field: simple(:field), value: simple(:term)) { term.with_field(field.to_s) }
        rule(field: simple(:field), group: simple(:node)) { node.with_field(field.to_s) }
        rule(operand: simple(:node)) { node }
        rule(or: sequence(:operands)) { Nodes::Or.new(operands:) }
        rule(and: sequence(:operands)) { Nodes::And.new(operands:) }
        rule(not: simple(:operand)) { Nodes::Not.new(operand:) }
      end

      def self.parse(query, fields: Oni::SearchCapabilities::ADVANCED_FIELDS.keys)
        return Result.new(tree: nil, violations: []) if query.strip.empty?

        too_deep = too_deep_at(query)
        return Result.new(tree: nil, violations: [violation(query, 'too deeply nested', too_deep)]) if too_deep

        raw = new.parse(query)
        violations = fields_in(raw).reject { |field| fields.include?(field.to_s) }.map do |field|
          violation(query, "'#{field}' is not an advanced field declared in /capabilities", field.offset)
        end
        return Result.new(tree: nil, violations:) if violations.any?

        Result.new(tree: Transform.new.apply(raw), violations: [])
      rescue Parslet::ParseFailed
        message, position = Diagnosis.new(query).call
        Result.new(tree: nil, violations: [violation(query, message, position)])
      rescue SystemStackError
        Result.new(tree: nil, violations: [violation(query, 'too deeply nested', 0)])
      end

      def self.violation(query, message, position) = Oni::Violation.new(field: 'query', message:, value: query, position:)

      def self.fields_in(raw)
        case raw
        when Hash then raw.flat_map { |key, value| key == :field ? [value] : fields_in(value) }
        when Array then raw.flat_map { |value| fields_in(value) }
        else []
        end
      end

      # Position of the bracket or NOT that nests deeper than MAX_DEPTH. Each bracket level tracks its
      # NOTs still waiting for an operand; a term or closing bracket supplies it.
      def self.too_deep_at(query)
        pending_nots = [0]
        Lexer.tokens(query).each do |token|
          case token.type
          when :open then pending_nots.push(0)
          when :close then pending_nots.pop if pending_nots.size > 1
          when :operator then pending_nots[-1] += 1 if token.text == 'NOT'
          end
          pending_nots[-1] = 0 if %i[word phrase close].include?(token.type)

          return token.position if pending_nots.size - 1 + pending_nots.sum > MAX_DEPTH
        end
        nil
      end
      private_class_method :violation, :fields_in, :too_deep_at

      private

      def keyword(name) = str(name) >> word_char.absent?

      def negation(operand) = (keyword('NOT') >> space? >> operand).as(:not)

      def bracketed(expression) = str('(') >> space? >> expression >> space? >> str(')')

      def binary(operand, operator, name)
        (operand.as(:operand) >> (space? >> keyword(operator) >> space? >> operand.as(:operand)).repeat(1)).as(name) | operand
      end
    end
  end
end
