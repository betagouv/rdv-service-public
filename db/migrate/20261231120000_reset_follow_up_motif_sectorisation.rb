class ResetFollowUpMotifSectorisation < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE motifs
      SET sectorisation_level = 'departement'
      WHERE follow_up = TRUE
        AND sectorisation_level IN ('agent', 'organisation')
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Previous sectorisation levels cannot be recovered"
  end
end
