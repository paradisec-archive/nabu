module Oni
  module AdvancedQuery
    # Finds the first syntax error in a query the Parser rejected, as [message, position]. Parslet's
    # own failures point into its grammar rather than at what the user wrote, so this walks the
    # query token by token instead.
    class Diagnosis
      UNTERMINATED_QUOTE = 'unterminated quote'.freeze

      def initialize(query)
        @query = query
      end

      def call
        expecting = :term
        last = nil
        brackets = [] # [position, field group?]

        Lexer.tokens(@query).each do |token|
          error = unexpected(token, expecting, last, brackets)
          return error if error

          expecting = next_expectation(token, expecting, brackets)
          last = token
        end

        at_end(expecting, last, brackets) || ['could not parse the query', @query.length]
      end

      private

      def unexpected(token, expecting, last, brackets)
        case expecting
        when :term then unexpected_term(token, last, brackets)
        when :value then unexpected_value(token)
        else unexpected_operator(token, last, brackets)
        end
      end

      def unexpected_term(token, last, brackets)
        case token.type
        when :unterminated then [UNTERMINATED_QUOTE, token.position]
        when :field then ['a field group cannot name another field', token.position] if brackets.last&.last
        when :operator then expected_term(token, last) unless token.text == 'NOT'
        when :close then last&.type == :open ? ['empty brackets', last.position] : expected_term(token, last)
        when :colon then ["expected a field name before ':'", token.position]
        end
      end

      def unexpected_value(token)
        case token.type
        when :unterminated then [UNTERMINATED_QUOTE, token.position]
        when :word, :phrase, :open then nil
        else ['expected a field value or opening bracket', token.position]
        end
      end

      def unexpected_operator(token, last, brackets)
        return if token.type == :word && last.type == :word
        return if token.type == :operator && token.text != 'NOT'
        return if token.type == :close && brackets.any?

        case token.type
        when :close then ['unexpected closing bracket', token.position]
        when :unterminated then [UNTERMINATED_QUOTE, token.position]
        when :field then ["expected AND or OR before '#{token.text}:'", token.position]
        else ["expected AND or OR before '#{token.text}'", token.position]
        end
      end

      def expected_term(token, last)
        return ["expected a term after '#{last.text}'", token.position] if last&.type == :operator

        ["expected a term before '#{token.text}'", token.position]
      end

      def next_expectation(token, expecting, brackets)
        case token.type
        when :field then :value
        when :open
          brackets.push([token.position, expecting == :value || brackets.last&.last])
          :term
        when :close
          brackets.pop
          :operator
        when :operator then :term
        else :operator
        end
      end

      def at_end(expecting, last, brackets)
        return ['expected a field value or opening bracket', @query.length] if expecting == :value
        return ["expected a term after '#{last.text}'", @query.length] if expecting == :term && last&.type == :operator
        return ['unclosed bracket', brackets.last.first] if brackets.any?

        nil
      end
    end
  end
end
