FactoryBot.define do
  factory :data_type do
    sequence(:name) { |n| "Data Type #{n}" }
  end
end
