class Agents::MotifsController < AgentAuthController
  include OrganisationsFilteredSearch

  def index
    skip_policy_scope # le périmètre est assuré par Agent::MotifPolicy::ScopeForRdvsList
    @motifs = Agent::MotifPolicy::ScopeForRdvsList.new(
      current_agent,
      Motif.where(organisation_id: searchable_organisation_ids)
    ).resolve.includes(:service).ordered_by_name
  end
end
