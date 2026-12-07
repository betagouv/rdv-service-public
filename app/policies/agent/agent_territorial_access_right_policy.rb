class Agent::AgentTerritorialAccessRightPolicy
  def initialize(current_agent, agent_territorial_access_right)
    @current_agent = current_agent
    @agent_territorial_access_right = agent_territorial_access_right
  end

  delegate :allow_to_manage_access_rights?, to: :territory_policy

  def update?
    allow_to_manage_access_rights? || allowed_to_make_other_admin?
  end

  def allowed_to_make_other_admin?
    territorial_admin? && agent_already_in_territory?
  end

  # cf. https://github.com/varvet/pundit#strong-parameters
  # Chaque champ n'est permis que si l'agent courant a le droit de le modifier ; les autres sont
  # silencieusement filtrés par `.permit` dans le contrôleur, pas besoin de vérifier après-coup.
  def permitted_attributes
    attributes = []
    attributes += %i[allow_to_manage_teams allow_to_manage_access_rights allow_to_invite_agents] if allow_to_manage_access_rights?
    attributes << :territory_admin if allowed_to_make_other_admin?
    attributes
  end

  private

  def territory_policy
    Agent::TerritoryPolicy.new(@current_agent, @agent_territorial_access_right.territory)
  end

  def territorial_admin?
    @current_agent.territorial_admin_in?(@agent_territorial_access_right.territory)
  end

  def agent_already_in_territory?
    territory = @agent_territorial_access_right.territory
    territory.organisations_agents.include?(@agent_territorial_access_right.agent) ||
      territory.agent_territorial_access_rights.exists?(agent_id: @agent_territorial_access_right.agent_id)
  end
end
