class CorrectEssenceEntityDates < ActiveRecord::Migration[8.1]
  def up
    execute(<<~SQL.squish)
      UPDATE entities
      INNER JOIN essences ON essences.id = entities.entity_id
      INNER JOIN items ON items.id = essences.item_id
      SET entities.originated_on = items.originated_on
      WHERE entities.entity_type = 'Essence' AND NOT (entities.originated_on <=> items.originated_on)
    SQL
  end

  def down; end
end
