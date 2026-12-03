require 'rails_helper'

describe Oni::AdvancedQuery::Parser do
  def term(text, field: nil, phrase: false)
    Oni::AdvancedQuery::Nodes::Term.new(field:, text:, phrase:)
  end

  def any_of(*operands) = Oni::AdvancedQuery::Nodes::Or.new(operands:)
  def all_of(*operands) = Oni::AdvancedQuery::Nodes::And.new(operands:)
  def negated(operand) = Oni::AdvancedQuery::Nodes::Not.new(operand:)

  def tree(query)
    result = described_class.parse(query)
    expect(result.violations).to be_empty
    result.tree
  end

  def violation(query)
    result = described_class.parse(query)
    expect(result).not_to be_valid
    expect(result.violations.length).to eq(1)
    result.violations.first.to_h
  end

  describe 'valid queries' do
    it 'parses a fielded term' do
      expect(tree('name: John')).to eq(term('John', field: 'name'))
    end

    it 'ignores whitespace around the colon' do
      expect(tree('name :John')).to eq(term('John', field: 'name'))
    end

    it 'reads an unquoted value of several words as one term' do
      expect(tree('name: West Alor')).to eq(term('West Alor', field: 'name'))
    end

    it 'parses a term with no field' do
      expect(tree('kurrama language')).to eq(term('kurrama language'))
    end

    it 'parses a quoted phrase' do
      expect(tree('description: "ratio 3:1"')).to eq(term('ratio 3:1', field: 'description', phrase: true))
    end

    it 'unescapes \" and \\\\ inside a phrase and keeps any other backslash' do
      expect(tree('"say \"hi\" \\\\ \d"')).to eq(term('say "hi" \\ \d', phrase: true))
    end

    it 'combines terms with AND and OR' do
      expect(tree('name: John AND description: Engineer')).to eq(all_of(term('John', field: 'name'), term('Engineer', field: 'description')))
      expect(tree('a OR b OR c')).to eq(any_of(term('a'), term('b'), term('c')))
    end

    it 'gives NOT precedence over AND, and AND over OR' do
      expect(tree('a OR b AND NOT c')).to eq(any_of(term('a'), all_of(term('b'), negated(term('c')))))
    end

    it 'parses a leading NOT' do
      expect(tree('NOT a')).to eq(negated(term('a')))
    end

    it 'groups with brackets' do
      expect(tree('name: John AND (description: Engineer OR description: developer)')).to eq(
        all_of(term('John', field: 'name'), any_of(term('Engineer', field: 'description'), term('developer', field: 'description')))
      )
    end

    it 'applies a field group to every term in the brackets' do
      expect(tree('name: (a OR (b AND NOT "c d")) AND e')).to eq(
        all_of(
          any_of(term('a', field: 'name'), all_of(term('b', field: 'name'), negated(term('c d', field: 'name', phrase: true)))),
          term('e')
        )
      )
    end

    it 'reads lowercase operators as words' do
      expect(tree('x and y or not z')).to eq(term('x and y or not z'))
    end

    it 'reads words that only start with an operator as words' do
      expect(tree('ANDROID ORBIT NOTE')).to eq(term('ANDROID ORBIT NOTE'))
    end

    it 'keeps wildcards and other engine syntax as literal text' do
      expect(tree('name: kur* AND ~fuzzy^2 AND te?t')).to eq(all_of(term('kur*', field: 'name'), term('~fuzzy^2'), term('te?t')))
    end

    it 'treats a blank query as matching everything' do
      result = described_class.parse("  \t")

      expect(result).to be_valid
      expect(result.tree).to be_nil
    end
  end

  describe 'invalid queries' do
    it 'reports an unclosed bracket at the bracket' do
      expect(violation('a AND (b OR c')).to eq(field: 'query', message: 'unclosed bracket', value: 'a AND (b OR c', position: 6)
    end

    it 'reports an unexpected closing bracket' do
      expect(violation('a) OR b')).to include(message: 'unexpected closing bracket', position: 1)
    end

    it 'reports a dangling operator at the end of the query' do
      expect(violation('a AND ')).to include(message: "expected a term after 'AND'", position: 6)
    end

    it 'reports an operator with nothing before it' do
      expect(violation('OR a')).to include(message: "expected a term before 'OR'", position: 0)
      expect(violation('a AND OR b')).to include(message: "expected a term after 'AND'", position: 6)
    end

    it 'reports an unterminated quote at the opening quote' do
      expect(violation('name: "West Alor')).to include(message: 'unterminated quote', position: 6)
      expect(violation('name: "West \"Alor\"')).to include(message: 'unterminated quote', position: 6)
    end

    it 'reports a missing field value, as in the spec example' do
      expect(violation('name: John AND (description:')).to include(message: 'expected a field value or opening bracket', position: 28)
    end

    it 'rejects A NOT B without AND' do
      expect(violation('a NOT b')).to include(message: "expected AND or OR before 'NOT'", position: 2)
    end

    it 'rejects a field inside an unquoted value' do
      expect(violation('name: West Alor description: linguistic')).to include(message: "expected AND or OR before 'description:'", position: 16)
    end

    it 'rejects a field inside a field group' do
      expect(violation('name: (a OR description: b)')).to include(message: 'a field group cannot name another field', position: 12)
    end

    it 'rejects empty brackets and a bare NOT' do
      expect(violation('()')).to include(message: 'empty brackets', position: 0)
      expect(violation('NOT')).to include(message: "expected a term after 'NOT'", position: 3)
    end

    it 'rejects a colon outside a phrase with no field name' do
      expect(violation(': a')).to include(message: "expected a field name before ':'", position: 0)
    end

    it 'rejects a term straight after a phrase' do
      expect(violation('"a b" c')).to include(message: "expected AND or OR before 'c'", position: 6)
    end

    it 'counts positions in code points' do
      expect(violation('name: Tók AND')).to include(position: 13)
    end

    it 'names an undeclared field at its position' do
      expect(violation('name: a OR title: b')).to include(message: "'title' is not an advanced field declared in /capabilities", position: 11)
    end

    it 'rejects brackets nested more than 32 deep at the bracket that goes too deep' do
      expect(described_class.parse("#{'(' * 32}a#{')' * 32}")).to be_valid
      expect(violation("#{'(' * 33}a#{')' * 33}")).to include(message: 'too deeply nested', position: 32)
    end

    it 'rejects a run of NOTs more than 32 deep, counting brackets too' do
      expect(violation("#{'NOT ' * 33}a")).to include(message: 'too deeply nested', position: 128)
      expect(violation("#{'NOT (' * 17}a#{')' * 17}")).to include(message: 'too deeply nested', position: 80)
    end

    it 'does not count NOTs whose operand has ended' do
      expect(described_class.parse(Array.new(40) { 'NOT a' }.join(' AND '))).to be_valid
    end

    it 'turns a stack overflow into a violation' do
      parser = instance_double(described_class)
      allow(described_class).to receive(:new).and_return(parser)
      allow(parser).to receive(:parse).and_raise(SystemStackError)

      expect(violation('a')).to include(message: 'too deeply nested', position: 0)
    end

    it 'checks fields against the declared advanced fields' do
      stub_const('Oni::SearchCapabilities::ADVANCED_FIELDS', { 'title' => {} })

      expect(described_class.parse('title: a')).to be_valid
    end
  end
end
