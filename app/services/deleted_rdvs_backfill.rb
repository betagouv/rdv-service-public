# Reconstitue des DeletedRdv à partir des versions PaperTrail "destroy" des RDV supprimés avant
# la mise en place de la table deleted_rdvs.
#
# Usage (depuis une console, une fois le code déployé) :
#   DeletedRdvsBackfill.new.call
#
# Un DeletedRdv a le même id que le RDV supprimé, donc le backfill peut être rejoué à volonté et ne
# touche pas aux RDV déjà tracés par le callback de Rdv (INSERT ... ON CONFLICT DO NOTHING). On évite
# volontairement l'upsert : il écraserait des lignes écrites au moment de la suppression, complètes,
# par des données reconstituées après coup (motif_name ou created_by_name pourraient devenir nil).
#
# Limites : les versions de RDV sont purgées après 1 an (CronJob::DestroyOldVersions), on ne peut donc
# pas remonter plus loin. Les RDV de plus de 2 ans sont ignorés, car ils seraient purgés dans la foulée.
class DeletedRdvsBackfill
  BATCH_SIZE = 1000
  RETENTION = 2.years

  # Retourne le nombre de lignes créées
  def call
    inserted = 0
    versions.find_in_batches(batch_size: BATCH_SIZE) do |batch|
      rows = rows_for(batch)
      next if rows.empty?

      inserted += DeletedRdv.insert_all(rows, unique_by: :id).length # rubocop:disable Rails/SkipsModelValidations
    end
    inserted
  end

  private

  # La table versions est grosse (plusieurs millions de lignes) et n'a pas d'index utile ici : la requête
  # parcourt la table par ordre d'id, par lots (find_in_batches), sans jamais tout charger.
  # - une seule requête par lot (contrairement à in_batches, qui fait un SELECT d'ids puis un SELECT *)
  # - seulement les colonnes utilisées : on évite de transférer object_changes
  # - le filtre de rétention est fait en SQL : les RDV purgés par le RGPD (starts_at > 2 ans) sont nombreux
  #   et on ne veut ni les transférer ni les parser
  def versions
    PaperTrail::Version
      .where(item_type: "Rdv", event: "destroy")
      .where.not(object: nil)
      .where("(object->>'starts_at')::timestamptz >= ?", RETENTION.ago)
      .select(:id, :item_id, :whodunnit, :created_at, :virtual_attributes, :object)
  end

  def rows_for(versions)
    motif_names = Motif.where(id: versions.filter_map { _1.object["motif_id"] }).pluck(:id, :name).to_h
    names = creator_names(versions)

    versions.map do |version|
      rdv = version.object
      virtual = version.virtual_attributes || {}
      {
        id: version.item_id,
        starts_at: rdv["starts_at"],
        ends_at: rdv["ends_at"],
        organisation_id: rdv["organisation_id"],
        motif_id: rdv["motif_id"],
        motif_name: motif_names[rdv["motif_id"]],
        lieu_id: rdv["lieu_id"],
        status: rdv["status"],
        created_by_type: rdv["created_by_type"],
        created_by_id: rdv["created_by_id"],
        created_by_name: names[[rdv["created_by_type"], rdv["created_by_id"]]],
        user_ids: Array(virtual["user_ids"]).uniq,
        agent_ids: Array(virtual["agent_ids"]).uniq,
        deleted_by_agent_id: agent_id_from_whodunnit(version.whodunnit),
        deleted_at: version.created_at,
      }
    end
  end

  # whodunnit ressemble à "[Agent] MARIE CLAIN (id=25901)" ; il est vidé après 1 an (RGPD).
  # On n'utilise que lui, avec le préfixe "[Agent]" : un "(id=N)" précédé de "[User]" est un id d'usager.
  # Si l'agent a été supprimé depuis, la page affiche simplement son id sans lien.
  def agent_id_from_whodunnit(whodunnit)
    whodunnit.to_s[/\A\[Agent\] .*\(id=(\d+)\)\z/, 1]&.to_i
  end

  def creator_names(versions)
    creators = versions.map { [_1.object["created_by_type"], _1.object["created_by_id"]] }.uniq
    { "Agent" => Agent, "User" => User }.flat_map do |type, klass|
      ids = creators.filter_map { |t, id| id if t == type }
      # unscoped : les usagers supprimés (soft delete) sont exclus par le default_scope
      klass.unscoped.where(id: ids).map { |record| [[type, record.id], record.full_name] }
    end.to_h
  end
end
