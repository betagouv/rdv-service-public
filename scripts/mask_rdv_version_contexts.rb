# Script one-shot pour masquer le contexte des versions PaperTrail des RDV
#
# Le script itère par batch de BATCH_SIZE ids croissants à partir de start_id. Chaque batch
# est commité dans sa propre transaction et le dernier id commité est loggé à chaque batch :
# le process peut donc être kill à tout instant, il suffit de relancer le script avec le
# dernier id loggé pour reprendre là où il s'est arrêté :
#
#   bin/rails runner scripts/mask_rdv_version_contexts.rb 4821003

class MaskRdvVersionContexts
  BATCH_SIZE = 10_000
  LOG_PREFIX = "[MaskRdvVersionContexts]".freeze
  MASKED_CONTEXT = "[masqué]".freeze

  def initialize(start_id = 0)
    @start_id = start_id
    @total_masked = 0
    @started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  def run!
    table_last_id = PaperTrail::Version.maximum(:id)
    puts "#{LOG_PREFIX} début : dernier id de la table = #{table_last_id}, start_id = #{@start_id}"

    loop do
      batch = PaperTrail::Version.where(item_type: "Rdv").where("id > ?", @start_id).order(:id).limit(BATCH_SIZE).to_a
      break if batch.empty?

      masked_in_batch = mask_batch(batch)
      @total_masked += masked_in_batch
      remaining_batch_count = (table_last_id - batch.last.id) / BATCH_SIZE
      puts "#{LOG_PREFIX} batch OK, dernier id = #{batch.last.id}, #{masked_in_batch} masquées dans ce batch, " \
           "total = #{@total_masked}, remaining_batch_count = #{remaining_batch_count}, écoulé = #{elapsed}s"

      @start_id = batch.last.id # pour la prochaine itération
    end

    puts "#{LOG_PREFIX} terminé, total masquées = #{@total_masked}, durée = #{elapsed}s"
  end

  private

  def elapsed
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started_at).round(1)
  end

  # Une transaction par batch : si le process est kill au milieu d'un batch, celui-ci est
  # rollback et le dernier id loggé reste bien le dernier batch commité.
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

MaskRdvVersionContexts.new(ARGV[0].to_i).run!
