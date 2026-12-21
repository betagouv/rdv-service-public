# TODO: supprimer après le 01/02/2027
#
# Script one-shot pour masquer le contexte des versions PaperTrail des RDV existantes
# peut-être relancé à partir du dernier id loggé
#
#   bin/rails runner scripts/mask_rdv_version_contexts.rb 12345

class MaskRdvVersionContexts
  include PaperTrailMask

  BATCH_SIZE = 3_000
  LOG_PREFIX = "[MaskRdvVersionContexts]".freeze

  def initialize(start_id = 0)
    @start_id = start_id
    @total_masked = 0
    @started_at = now
  end

  def run!
    table_last_id = PaperTrail::Version.maximum(:id)
    puts "#{LOG_PREFIX} début : dernier id de la table = #{table_last_id}, start_id = #{@start_id}"

    loop do
      rows = PaperTrail::Version.select(:id, :item_type, :object, :object_changes).where("id > ?", @start_id).order(:id).limit(BATCH_SIZE).to_a
      break if rows.empty?

      versions_batch = rows.select { it.item_type == "Rdv" }
      masked_count_in_batch = PaperTrail::Version.transaction do # la transaction améliore les perfs en limitant les commits
        versions_batch.map { mask_version(it) == :masked ? 1 : 0 }.sum
      end
      @total_masked += masked_count_in_batch
      remaining_batch_count = (table_last_id - rows.last.id) / BATCH_SIZE
      puts "#{LOG_PREFIX} versions_batch OK, dernier id = #{rows.last.id}, #{masked_count_in_batch} masquées dans ce batch, " \
           "total = #{@total_masked}, remaining_batch_count = #{remaining_batch_count}, écoulé = #{elapsed}s"

      @start_id = rows.last.id # pour la prochaine itération
    end

    puts "#{LOG_PREFIX} terminé, total masquées = #{@total_masked}, durée = #{elapsed}s"
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def elapsed = (now - @started_at).round(1)

  def mask_version(version)
    updates = {}
    if version.object&.fetch("context", nil).present?
      updates[:object] = version.object
      updates[:object]["context"] = paper_trail_mask_value(updates[:object]["context"]) # scalaire dans object
    end
    if version.object_changes && version.object_changes["context"]&.any?(&:present?)
      updates[:object_changes] = version.object_changes
      updates[:object_changes]["context"] = updates[:object_changes]["context"].map { paper_trail_mask_value(it) } # [avant, après]
    end
    return if updates.empty?

    version.update_columns(**updates) # rubocop:disable Rails/SkipsModelValidations
    :masked
  end
end

MaskRdvVersionContexts.new(ARGV[0].to_i).run! if __FILE__ == $PROGRAM_NAME
