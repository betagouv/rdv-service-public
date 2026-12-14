class CronJob::DeleteExpiredRdvContexts < CronJob
  def perform
    # suppression en masse, sans validation des vieux RDV ni callbacks (webhooks, paper trail)
    rdvs_with_contexts_to_clean.update_all(context: nil, context_deleted_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def rdvs_with_contexts_to_clean
    Rdv
      .joins(organisation: :territory)
      .where(territories: { enable_context_field: true })
      .where.not(context: nil)
      .where(context_deleted_at: nil)
      .where("rdvs.starts_at + make_interval(months => territories.context_deletion_delay_in_months) <= ?", Time.zone.now)
  end
end
