# ## Schema Information
#
# Table name: `entities`
# Database name: `primary`
#
# ### Columns
#
# Name                   | Type               | Attributes
# ---------------------- | ------------------ | ---------------------------
# **`id`**               | `bigint`           | `not null, primary key`
# **`entity_type`**      | `string(255)`      | `not null`
# **`essences_count`**   | `integer`          | `default(0), not null`
# **`identifier`**       | `string(255)`      | `not null`
# **`identifier_sort`**  | `string(255)`      |
# **`items_count`**      | `integer`          | `default(0), not null`
# **`media_types`**      | `string(1000)`     |
# **`member_of`**        | `string(255)`      |
# **`originated_on`**    | `date`             |
# **`private`**          | `boolean`          | `default(FALSE), not null`
# **`title`**            | `string(255)`      |
# **`created_at`**       | `datetime`         | `not null`
# **`updated_at`**       | `datetime`         | `not null`
# **`entity_id`**        | `integer`          | `not null`
#
# ### Indexes
#
# * `index_entities_on_entity_type_and_entity_id` (_unique_):
#     * **`entity_type`**
#     * **`entity_id`**
# * `index_entities_on_entity_type_and_member_of`:
#     * **`entity_type`**
#     * **`member_of`**
# * `index_entities_on_identifier`:
#     * **`identifier`**
# * `index_entities_on_identifier_sort`:
#     * **`identifier_sort`**
# * `index_entities_on_member_of`:
#     * **`member_of`**
#
class Entity < ApplicationRecord
  include SearchSortable

  belongs_to :entity, polymorphic: true

  before_save { self.identifier_sort = self.class.identifier_sort_key(identifier) }

  # Truncated to fit the column; differences past it fall back to the entities.id tie-breaker.
  def self.identifier_sort_key(identifier)
    natural_sort_key(identifier)&.first(255)
  end

  validates :entity_type, presence: true
  validates :entity_id, presence: true, uniqueness: { scope: :entity_type }
  validates :identifier, presence: true

  # NOTE: Only exist for abilities
  has_one :collection, foreign_key: :id, primary_key: :entity_id
  has_one :item, foreign_key: :id, primary_key: :entity_id
  has_one :essence, foreign_key: :id, primary_key: :entity_id
end
