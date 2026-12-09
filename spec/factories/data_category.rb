FactoryBot.define do
  factory :data_category do
    sequence(:name) { |n| "Data Category #{n}" }
  end
end
