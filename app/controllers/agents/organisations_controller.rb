class Agents::OrganisationsController < AgentAuthController
  include OrganisationsFilteredSearch

  def index
    skip_policy_scope # le périmètre est assuré par Agent::OrganisationPolicy::Scope
    @organisations = Agent::OrganisationPolicy::Scope.apply(current_agent, Organisation).order(:name)
  end
end
