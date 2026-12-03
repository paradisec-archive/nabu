require 'helpers/ro_crate_api_schema_helpers'

RSpec.configure do |config|
  config.include RoCrateApiSchema, type: :request
end
