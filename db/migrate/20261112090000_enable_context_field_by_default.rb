class EnableContextFieldByDefault < ActiveRecord::Migration[8.1]
  def up
    change_column_default :territories, :enable_context_field, true
    add_column :territories, :context_deletion_delay_in_months, :integer, default: 3, null: false, comment: "Délai en mois après le début du RDV avant suppression automatique du contexte"
    add_column :rdvs, :context_deleted_at, :datetime, comment: "Date à laquelle le champ contexte a été supprimé automatiquement"

    # On exclut les espaces qui ont désactivé explicitement le contexte
    opted_out_territory_ids = PaperTrail::Version
      .where(item_type: "Territory", event: "update")
      .where("object_changes @> ?::jsonb", { enable_context_field: [true, false] }.to_json) # @> = inclut
      .select(:item_id)
      .distinct

    # On met l'expiration à 2 ans pour les espaces qui ont déjà le champ activé
    already_enabled = Territory.where(enable_context_field: true)
    Rails.logger.info "- #{already_enabled.count} espaces ont déjà le champ contexte activé : leur délai est posé à 2 ans"
    already_enabled.update_all(context_deletion_delay_in_months: 24)

    to_enable = Territory.where(enable_context_field: false).where.not(id: opted_out_territory_ids)
    to_leave_disabled = Territory.where(enable_context_field: false).where(id: opted_out_territory_ids)
    Rails.logger.info "- #{to_enable.count} espaces vont voir le champ contexte être activé"
    Rails.logger.info "- #{to_leave_disabled.count} espaces vont rester sans champ contexte, car ils l'ont explicitement désactivé"

    PaperTrail.request(whodunnit: "migration EnableContextFieldByDefault") do
      to_enable.find_each { it.update!(enable_context_field: true) }
    end
  end

  def down
    remove_column :rdvs, :context_deleted_at
    remove_column :territories, :context_deletion_delay_in_months
    change_column_default :territories, :enable_context_field, false
  end
end
