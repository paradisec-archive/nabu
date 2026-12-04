require 'json_schemer'

module RoCrateApiSchema
  SEARCH_REQUEST = '#/paths/~1search/post/requestBody/content/application~1json/schema'.freeze
  SEARCH_RESPONSE = '#/paths/~1search/post/responses/200/content/application~1json/schema'.freeze

  def self.openapi
    @openapi ||= JSONSchemer.openapi(YAML.safe_load_file(Rails.root.join('spec/support/schema/ro-crate-api-0.6.0.yaml')))
  end

  # name: a components/schemas name ('Capabilities') or a JSON pointer starting with '#/'
  def self.schema(name) = name.start_with?('#/') ? openapi.ref(name) : openapi.schema(name)

  def expect_valid_against_schema(body, name)
    errors = RoCrateApiSchema.schema(name).validate(body).map { |e| e['error'] }
    expect(errors).to be_empty, "#{name}:\n#{errors.join("\n")}"
  end
end
