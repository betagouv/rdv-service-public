class CronJob::SanityCheckAgentTerritorialAccessRightsJob < CronJob
  def perform
    missing_pairs = (
      AgentRole.joins(:organisation).distinct.pluck(:agent_id, "organisations.territory_id") -
      AgentTerritorialAccessRight.distinct.pluck(:agent_id, :territory_id)
    ).uniq
    return if missing_pairs.empty?

    missing_pairs.each do |agent_id, territory_id|
      AgentTerritorialAccessRight.create!(agent_id:, territory_id:)
    end

    Sentry.capture_message(
      "Droits d'accès territoriaux manquants recréés",
      level: :warning,
      extra: { created_pairs: missing_pairs.map { |agent_id, territory_id| { agent_id:, territory_id: } } }
    )
  end
end
