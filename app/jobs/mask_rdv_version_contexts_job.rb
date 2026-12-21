# Job one-shot lancé à la main en production pour masquer le contexte des versions PaperTrail des RDV :
#
#   bin/rails runner "MaskRdvVersionContextsJob.perform_now(0)"
#
# Le job itère par batch de BATCH_SIZE ids croissants à partir de start_id. Il ne se ré-enqueue
# jamais et ne retry jamais : chaque batch est commité dans sa propre transaction et le dernier
# id commité est loggé à chaque batch. Le process peut donc être kill à tout instant, il suffit
# de relancer le job avec le dernier id loggé pour reprendre là où il s'est arrêté :
#
#   bin/rails runner "MaskRdvVersionContextsJob.perform_now(4821003)"
#
# On hérite de ActiveJob::Base et non de ApplicationJob pour ne pas hériter du retry_on
# de DefaultJobBehaviour, et on le lance en perform_now (runner/console) plutôt qu'en
# perform_later : en perform_later, GoodJob re-exécuterait un job interrompu au prochain boot.
#
class MaskRdvVersionContextsJob < ActiveJob::Base
  BATCH_SIZE = 10_000
  LOG_PREFIX = "[MaskRdvVersionContextsJob]".freeze
  # Même valeur que PaperTrailMask::MASKED_VALUE (branche feat/stop-versions-rdvs-context) :
  # on masque le contexte des versions existantes au lieu de supprimer la clé, pour que
  # les anciennes versions aient la même forme que celles créées après ce déploiement.
  MASKED_CONTEXT = "[masqué]".freeze

  def perform(start_id = 0)
    table_last_id = PaperTrail::Version.last.id
    batch_start_id = start_id
    total_masked = 0

    loop do
      batch = PaperTrail::Version.where(item_type: "Rdv").where("id > ?", batch_start_id).order(:id).limit(BATCH_SIZE).to_a
      break if batch.empty?

      masked_in_batch = mask_batch(batch)
      total_masked += masked_in_batch
      remaining_batch_count = (table_last_id - batch.last.id) / BATCH_SIZE
      Rails.logger.info("#{LOG_PREFIX} batch OK, dernier id = #{batch.last.id}, #{masked_in_batch} masquées dans ce batch, total = #{total_masked}, remaining_batch_count = #{remaining_batch_count}")

      batch_start_id = batch.last.id # pour la prochaine itération
    end

    Rails.logger.info("#{LOG_PREFIX} terminé, total masquées = #{total_masked}")
  end

  private

  def mask_batch(batch)
    masked_count = 0
    PaperTrail::Version.transaction do
      batch.each do |version|
        columns = {}
        columns[:object] = mask_context(version.object) if version.object&.fetch("context", nil).present?
        if version.object_changes && version.object_changes["context"]&.any?(&:present?)
          columns[:object_changes] = mask_context(version.object_changes)
        end
        next if columns.empty?

        version.update_columns(**columns) # rubocop:disable Rails/SkipsModelValidations
        masked_count += 1
      end
    end
    masked_count
  end

  def mask_context(hash)
    value = hash["context"]
    hash["context"] = value.is_a?(Array) ? value.map { mask_value(it) } : mask_value(value)
    hash
  end

  def mask_value(value)
    value.present? ? MASKED_CONTEXT : value
  end
end
