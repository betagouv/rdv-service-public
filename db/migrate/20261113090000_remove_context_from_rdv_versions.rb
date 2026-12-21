class RemoveContextFromRdvVersions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  BATCH_SIZE = 1_000
  LOG_EVERY = 10_000
  # Même valeur que PaperTrailMask::MASKED_VALUE (branche feat/stop-versions-rdvs-context) :
  # on masque le contexte des versions existantes au lieu de supprimer la clé, pour que
  # les anciennes versions aient la même forme que celles créées après ce déploiement.
  MASKED_CONTEXT = "[masqué]".freeze

  # Sans index GIN, la recherche `object ? 'context'` fait un seq scan de toute la table versions
  # (parsing jsonb ligne à ligne, plusieurs minutes en prod). Les index partiels ne référencent
  # que les lignes contenant la clé, ils sont donc petits et rapides à construire.
  # Ils ne servent qu'à cette migration : créés et supprimés en CONCURRENTLY pour ne pas
  # bloquer les écritures en production.
  def up
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    add_index :versions, :object, using: :gin, where: "object ? 'context'", algorithm: :concurrently, name: "tmp_versions_object_has_context_gin"
    add_index :versions, :object_changes, using: :gin, where: "object_changes ? 'context'", algorithm: :concurrently, name: "tmp_versions_object_changes_has_context_gin"

    versions = PaperTrail::Version.where(item_type: "Rdv").where("object ? 'context' OR object_changes ? 'context'")
    total = versions.count
    Rails.logger.info("[RemoveContextFromRdvVersions] début : #{total} versions Rdv avec un contexte à masquer")

    masked_count = 0
    versions.find_each(batch_size: BATCH_SIZE) do |version|
      columns = {}
      columns[:object] = mask_context(version.object) if version.object&.key?("context")
      columns[:object_changes] = mask_context(version.object_changes) if version.object_changes&.key?("context")
      version.update_columns(**columns) if columns.any?
      masked_count += 1
      log_progress(masked_count:, total:, started_at:) if (masked_count % LOG_EVERY).zero?
    end

    remove_index :versions, name: "tmp_versions_object_has_context_gin", algorithm: :concurrently
    remove_index :versions, name: "tmp_versions_object_changes_has_context_gin", algorithm: :concurrently

    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    Rails.logger.info("[RemoveContextFromRdvVersions] terminé : #{masked_count}/#{total} versions masquées en #{elapsed.round(1)}s")
  end

  def down
    # irréversible : les contextes masqués dans les versions ne peuvent pas être restaurés
  end

  private

  # Remplace la valeur de "context" par MASKED_CONTEXT (nil et "" sont conservés),
  # comme le fait PaperTrailMask pour les nouvelles versions.
  def mask_context(hash)
    value = hash["context"]
    hash["context"] = value.is_a?(Array) ? value.map { |v| mask_value(v) } : mask_value(value)
    hash
  end

  def mask_value(value)
    value.present? ? MASKED_CONTEXT : value
  end

  def log_progress(masked_count:, total:, started_at:)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    percent = total.positive? ? (masked_count * 100.0 / total).round : 100
    eta = masked_count.positive? ? ((total - masked_count) * elapsed / masked_count).round : nil
    eta_str = eta&.positive? ? ", ETA restante #{eta}s" : ""
    Rails.logger.info("[RemoveContextFromRdvVersions] #{masked_count}/#{total} (#{percent} %) masquées, écoulé #{elapsed.round(1)}s#{eta_str}")
  end
end
