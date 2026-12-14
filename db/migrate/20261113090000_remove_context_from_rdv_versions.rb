class RemoveContextFromRdvVersions < ActiveRecord::Migration[8.1]
  # Depuis que Rdv a `has_paper_trail(skip: [:context])`, les nouvelles versions ne stockent plus
  # le contexte, mais les anciennes versions existantes en base le contiennent encore en clair.
  def up
    PaperTrail::Version
      .where(item_type: "Rdv")
      .where("object ? 'context' OR object_changes ? 'context'")
      .find_each do |version|
        columns = {}
        columns[:object] = version.object.except("context") if version.object&.key?("context")
        columns[:object_changes] = version.object_changes.except("context") if version.object_changes&.key?("context")
        version.update_columns(**columns)
      end
  end

  def down
    # irréversible : les contextes retirés des versions ne peuvent pas être restaurés
  end
end
