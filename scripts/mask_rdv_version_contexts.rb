# Script one-shot pour masquer le contexte des versions PaperTrail des RDV existantes
# peut-être relancé à partir du dernier id loggé
#
#   bin/rails runner scripts/mask_rdv_version_contexts.rb 12345

class MaskRdvVersionContexts
  BATCH_SIZE = 10_000
  LOG_PREFIX = "[MaskRdvVersionContexts]".freeze

  # Même règle que PaperTrailMask (nil et "" conservés), exprimée en SQL pour faire un
  # seul UPDATE par batch au lieu d'un UPDATE par ligne.
  MASK_FUNCTION = <<~SQL.squish.freeze
    CREATE OR REPLACE FUNCTION mask_context_jsonb(v jsonb) RETURNS jsonb
    LANGUAGE sql IMMUTABLE AS $$
      SELECT CASE
        WHEN v IS NULL THEN NULL
        WHEN jsonb_typeof(v) = 'null' OR v #>> '{}' = '' THEN v
        ELSE '#{PaperTrailMask::MASKED_VALUE.to_json}'::jsonb
      END
    $$
  SQL

  # Lignes dont le contexte contient une valeur présente à masquer
  HAS_MASKABLE_CONTEXT = <<~SQL.squish.freeze
    (object ->> 'context' IS NOT NULL AND object ->> 'context' <> '')
    OR (object_changes ? 'context' AND EXISTS (
      SELECT 1 FROM jsonb_array_elements(object_changes -> 'context') e
      WHERE e #>> '{}' IS NOT NULL AND e #>> '{}' <> ''))
  SQL

  SET_CLAUSE = <<~SQL.squish.freeze
    object = CASE WHEN object ? 'context'
                  THEN jsonb_set(object, '{context}', mask_context_jsonb(object -> 'context'))
                  ELSE object END,
    object_changes = CASE WHEN object_changes ? 'context'
                          THEN jsonb_set(object_changes, '{context}',
                                 (SELECT jsonb_agg(mask_context_jsonb(e))
                                  FROM jsonb_array_elements(object_changes -> 'context') e))
                          ELSE object_changes END
  SQL

  def initialize(start_id = 0)
    @start_id = start_id
    @total_masked = 0
    @started_at = now
  end

  def run!
    connection = ActiveRecord::Base.connection
    connection.execute(MASK_FUNCTION)
    table_last_id = PaperTrail::Version.maximum(:id)
    puts "#{LOG_PREFIX} début : dernier id de la table = #{table_last_id}, start_id = #{@start_id}"

    loop do
      rows = PaperTrail::Version.select(:id, :item_type).where("id > ?", @start_id).order(:id).limit(BATCH_SIZE).to_a
      break if rows.empty?

      rdv_ids = rows.select { it.item_type == "Rdv" }.map(&:id)
      masked_count_in_batch = PaperTrail::Version.transaction do # la transaction améliore les perfs en limitant les commits
        PaperTrail::Version.where(id: rdv_ids).where(HAS_MASKABLE_CONTEXT).update_all(SET_CLAUSE) # rubocop:disable Rails/SkipsModelValidations
      end
      @total_masked += masked_count_in_batch
      remaining_batch_count = (table_last_id - rows.last.id) / BATCH_SIZE
      puts "#{LOG_PREFIX} versions_batch OK, dernier id = #{rows.last.id}, #{masked_count_in_batch} masquées dans ce batch, " \
           "total = #{@total_masked}, remaining_batch_count = #{remaining_batch_count}, écoulé = #{elapsed}s"

      @start_id = rows.last.id # pour la prochaine itération
    end

    puts "#{LOG_PREFIX} terminé, total masquées = #{@total_masked}, durée = #{elapsed}s"
  ensure
    connection&.execute("DROP FUNCTION IF EXISTS mask_context_jsonb(jsonb)")
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def elapsed = (now - @started_at).round(1)
end

MaskRdvVersionContexts.new(ARGV[0].to_i).run! if __FILE__ == $PROGRAM_NAME
