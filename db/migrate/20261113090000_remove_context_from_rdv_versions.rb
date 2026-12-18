class RemoveContextFromRdvVersions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Sans index GIN, la recherche `object ? 'context'` fait un seq scan de toute la table versions
  # (parsing jsonb ligne à ligne, plusieurs minutes en prod). Les index partiels ne référencent
  # que les lignes contenant la clé, ils sont donc petits et rapides à construire.
  # Ils ne servent qu'à cette migration : créés et supprimés en CONCURRENTLY pour ne pas
  # bloquer les écritures en production.
  def up
    add_index :versions, :object, using: :gin, where: "object ? 'context'", algorithm: :concurrently, name: "tmp_versions_object_has_context_gin"
    add_index :versions, :object_changes, using: :gin, where: "object_changes ? 'context'", algorithm: :concurrently, name: "tmp_versions_object_changes_has_context_gin"

    PaperTrail::Version
      .where(item_type: "Rdv")
      .where("object ? 'context' OR object_changes ? 'context'")
      .find_each do |version|
        columns = {}
        columns[:object] = version.object.except("context") if version.object&.key?("context")
        columns[:object_changes] = version.object_changes.except("context") if version.object_changes&.key?("context")
        version.update_columns(**columns)
      end

    remove_index :versions, name: "tmp_versions_object_has_context_gin", algorithm: :concurrently
    remove_index :versions, name: "tmp_versions_object_changes_has_context_gin", algorithm: :concurrently
  end

  def down
    # irréversible : les contextes retirés des versions ne peuvent pas être restaurés
  end
end
