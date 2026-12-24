class AddIndexOnDestroyVersions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Index partiel : seules les versions de suppression sont indexées (quelques % de la table), donc
  # l'index est petit et ne ralentit quasiment pas les écritures.
  # Il sert permet de faire des requêtes rapides sur les éléments supprimés, ce qui est souvent utile au support.
  def change
    add_index :versions, %i[item_type id],
              where: "event = 'destroy'",
              name: "index_versions_on_item_type_and_id_where_destroy",
              algorithm: :concurrently
  end
end
