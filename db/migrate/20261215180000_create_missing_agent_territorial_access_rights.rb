class CreateMissingAgentTerritorialAccessRights < ActiveRecord::Migration[8.1]
  def up
    missing_pairs = (
      AgentRole.joins(:organisation).distinct.pluck(:agent_id, "organisations.territory_id") -
        AgentTerritorialAccessRight.distinct.pluck(:agent_id, :territory_id)
    ).uniq

    missing_pairs.each do |agent_id, territory_id|
      AgentTerritorialAccessRight.create!(agent_id:, territory_id:)
    end
  end

  def down
    # Non réversible : on ne peut pas distinguer les droits créés ici des droits préexistants
  end
end
