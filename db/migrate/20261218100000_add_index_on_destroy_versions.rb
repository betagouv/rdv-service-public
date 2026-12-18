class AddIndexOnDestroyVersions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Index partiel : seules les versions de suppression sont indexées (quelques % de la table), donc
  # l'index est petit et ne ralentit quasiment pas les écritures.
  # Il sert à retrouver des éléments supprimés quand on ne connaît pas leur id (ex. DeletedRdvsBackfill),
  # triés par id (donc chronologiquement), avec ou sans filtre sur item_type.
  def change
    add_index :versions, %i[item_type id],
              where: "event = 'destroy'",
              name: "index_versions_on_item_type_and_id_where_destroy",
              algorithm: :concurrently
  end
end
