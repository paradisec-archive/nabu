module Oni
  module AdvancedQuery
    # Turns a parsed advanced query into OpenSearch DSL. Every value matches all its words in any
    # order, ignoring case; a phrase matches its words together, in order. searchkick_search2 is the
    # search-time analyser: the index analyser adds shingles that operator 'and' would then require.
    class Translator
      ANALYZER = 'searchkick_search2'.freeze
      SEGMENTS_FIELD = 'segments.text.analyzed'.freeze
      UNFIELDED_FIELDS = Nabu::SearchFields::PUBLIC_TEXT.map { |field| "#{field}.analyzed" }.freeze

      def translate(node)
        case node
        when Nodes::Or then any_of(node.operands.map { |operand| translate(operand) })
        when Nodes::And then { bool: { must: node.operands.map { |operand| translate(operand) } } }
        when Nodes::Not then { bool: { must_not: [translate(node.operand)] } }
        when Nodes::Term then node.field ? fielded(node) : unfielded(node)
        end
      end

      # A query on segment text alone, matching any term that searches segments outside a NOT; nil
      # when there is none. Used to fetch the matching segments, never to decide which records match.
      def segments_query(node)
        terms = segment_terms(node)
        any_of(terms.map { |term| text_clause(SEGMENTS_FIELD, term) }) if terms.any?
      end

      private

      def fielded(term)
        declaration = SearchCapabilities::ADVANCED_FIELDS.fetch(term.field)
        clauses = declaration[:index_fields].map do |entity_type, index_fields|
          { bool: { filter: [{ term: { entity_type: } }], must: [any_of(index_fields.map { |field| text_clause("#{field}.analyzed", term) })] } }
        end
        clauses << segments(term) if declaration[:segments]
        any_of(clauses)
      end

      # The fields basic search uses: every public text field, plus segments.
      def unfielded(term)
        multi_match = { query: term.text, fields: UNFIELDED_FIELDS, analyzer: ANALYZER }
        multi_match.merge!(term.phrase ? { type: 'phrase' } : { type: 'cross_fields', operator: 'and' })
        any_of([{ multi_match: }, segments(term)])
      end

      def segments(term)
        { nested: { path: 'segments', ignore_unmapped: true, score_mode: 'max', query: text_clause(SEGMENTS_FIELD, term) } }
      end

      def text_clause(field, term)
        return { match_phrase: { field => { query: term.text, analyzer: ANALYZER } } } if term.phrase

        { match: { field => { query: term.text, operator: 'and', analyzer: ANALYZER } } }
      end

      def any_of(clauses)
        return clauses.first if clauses.one?

        { bool: { should: clauses, minimum_should_match: 1 } }
      end

      def segment_terms(node)
        case node
        when Nodes::Or, Nodes::And then node.operands.flat_map { |operand| segment_terms(operand) }
        when Nodes::Term then node.field.nil? || SearchCapabilities::ADVANCED_FIELDS.dig(node.field, :segments) ? [node] : []
        else []
        end
      end
    end
  end
end
