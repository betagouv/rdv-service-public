class Agents::MotifsController < AgentAuthController
  include OrganisationsFilteredSearch

  def search
    skip_authorization # le périmètre est assuré par Agent::MotifPolicy::ScopeForRdvsList
    motifs = Agent::MotifPolicy::ScopeForRdvsList.new(
      current_agent,
      Motif.where(organisation_id: searchable_organisation_ids)
    ).resolve
    motifs = name_matching(motifs, "motifs", search_term) if search_term
    @motifs = motifs.includes(:service).ordered_by_name.limit(MAX_RESULTS)
  end
end
