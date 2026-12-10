class Admin::Territories::AgentTerritorialAccessRightsController < Admin::Territories::BaseController
  def update
    agent = Agent.find(params[:id])
    access_rights = AgentTerritorialAccessRight.find_by!(agent:, territory: current_territory)
    authorize(access_rights, policy_class:)

    permitted_attributes = policy_class.new(current_agent, access_rights).permitted_attributes
    permitted_params = params.require(:agent_territorial_access_right).permit(*permitted_attributes)

    access_rights.assign_attributes(permitted_params)
    authorize(access_rights, policy_class:)

    if access_rights.save
      # Recalcul immédiat du statut "sensible" pour ne pas attendre le job quotidien
      # CronJob::RefreshAgentsSensitiveAccountJob si le changement de rôle rend l'agent sensible.
      AgentSensitiveAccountCalculator.refresh_agent!(agent)

      flash[:success] = "Droits d'accès mis à jour"
    else
      flash[:error] = access_rights.errors.full_messages.to_sentence
    end
    redirect_to edit_admin_territory_agent_path(territory_id: current_territory.id, id: agent.id)
  end

  private

  def policy_class = Agent::AgentTerritorialAccessRightPolicy
end
