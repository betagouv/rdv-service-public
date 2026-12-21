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
class MaskRdvVersionContextsJob < ActiveJob::Base # rubocop:disable Rails/ApplicationJob -- pas de retry_on possible, ce job ne doit jamais être retenté automatiquement
  BATCH_SIZE = 10_000
  LOG_PREFIX = "[MaskRdvVersionContextsJob]".freeze
  # Même valeur que PaperTrailMask::MASKED_VALUE (branche feat/stop-versions-rdvs-context) :
  # on masque le contexte des versions existantes au lieu de supprimer la clé, pour que
  # les anciennes versions aient la même forme que celles créées après ce déploiement.
  MASKED_CONTEXT = "[masqué]".freeze

  def perform(start_id = 0)
    last_id = start_id
    total_masked = 0

    loop do
      batch = PaperTrail::Version.where(item_type: "Rdv").where("id > ?", last_id).order(:id).limit(BATCH_SIZE).to_a
      break if batch.empty?

      masked_in_batch = mask_batch(batch)
      last_id = batch.last.id
      total_masked += masked_in_batch
      Rails.logger.info("#{LOG_PREFIX} batch OK, dernier id = #{last_id}, #{masked_in_batch} masquées dans ce batch, total = #{total_masked}")
    end

    Rails.logger.info("#{LOG_PREFIX} terminé, dernier id = #{last_id}, total masquées = #{total_masked}")
  end

  private

  # Une transaction par batch : si le process est kill au milieu d'un batch, celui-ci est
  # rollback et le dernier id loggé reste bien le dernier batch commité.
  def mask_batch(batch)
    masked_count = 0
    PaperTrail::Version.transaction do
      batch.each do |version|
        columns = {}
        columns[:object] = mask_context(version.object) if version.object&.key?("context")
        columns[:object_changes] = mask_context(version.object_changes) if version.object_changes&.key?("context")
        next if columns.empty?

        version.update_columns(**columns) # rubocop:disable Rails/SkipsModelValidations
        masked_count += 1
      end
    end
    masked_count
  end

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
end
