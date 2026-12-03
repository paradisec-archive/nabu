class AddIdentifierSortToEntities < ActiveRecord::Migration[8.1]
  def up
    add_column :entities, :identifier_sort, :string
    backfill
    add_index :entities, :identifier_sort
  end

  def down
    remove_column :entities, :identifier_sort
  end

  private

  # One CASE update per batch rather than a statement per row.
  def backfill
    select_rows('SELECT id, identifier FROM entities').each_slice(1000) do |rows|
      cases = rows.map { |id, identifier| "WHEN #{id.to_i} THEN #{connection.quote(Entity.identifier_sort_key(identifier))}" }
      execute("UPDATE entities SET identifier_sort = CASE id #{cases.join(' ')} END WHERE id IN (#{rows.map { |id, _| id.to_i }.join(',')})")
    end
  end
end
