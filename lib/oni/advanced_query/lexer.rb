require 'strscan'

module Oni
  module AdvancedQuery
    # Splits an advanced query into tokens, for error messages and the nesting check. Parsing is
    # the Parser's job; this only has to agree with it on where tokens start.
    module Lexer
      Token = Data.define(:type, :text, :position)

      OPERATORS = %w[AND OR NOT].freeze

      # A character of a word or field name; the Parser matches words with this too.
      WORD_CHAR = '[^\s():"]'.freeze

      def self.tokens(query)
        scanner = StringScanner.new(query)
        tokens = []
        until scanner.eos?
          next if scanner.skip(/\s+/)

          tokens << next_token(scanner)
        end
        tokens
      end

      def self.next_token(scanner)
        position = scanner.charpos
        return Token.new(:open, '(', position) if scanner.skip(/\(/)
        return Token.new(:close, ')', position) if scanner.skip(/\)/)
        return Token.new(:colon, ':', position) if scanner.skip(/:/)
        return Token.new(:phrase, scanner.matched, position) if scanner.scan(/"(?:\\["\\]|[^"\\]|\\)*+"/)
        return Token.new(:unterminated, scanner.matched, position) if scanner.scan(/".*/m)

        word_token(scanner, position)
      end

      def self.word_token(scanner, position)
        word = scanner.scan(/#{WORD_CHAR}+/o)
        return Token.new(:operator, word, position) if OPERATORS.include?(word)
        return Token.new(:field, word, position) if scanner.skip(/\s*:/)

        Token.new(:word, word, position)
      end

      private_class_method :next_token, :word_token
    end
  end
end
