class Agents::LieuxController < AgentAuthController
  include OrganisationsFilteredSearch

  def index
    skip_policy_scope # le périmètre est assuré par Agent::LieuPolicy::Scope
    @lieux = Agent::LieuPolicy::Scope.new(
      current_agent,
      Lieu.enabled.where(organisation_id: searchable_organisation_ids)
    ).resolve.includes(:organisation).ordered_by_name
  end
end
