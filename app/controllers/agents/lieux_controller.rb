class Agents::LieuxController < AgentAuthController
  include OrganisationsFilteredSearch

  def search
    skip_authorization # le périmètre est assuré par Agent::LieuPolicy::Scope
    lieux = Agent::LieuPolicy::Scope.new(
      current_agent,
      Lieu.enabled.where(organisation_id: searchable_organisation_ids)
    ).resolve
    lieux = name_matching(lieux, "lieux", search_term) if search_term
    @lieux = lieux.includes(:organisation).ordered_by_name.limit(MAX_RESULTS)
  end
end
