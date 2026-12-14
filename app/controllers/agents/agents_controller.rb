class Agents::AgentsController < AgentAuthController
  respond_to :json

  MAX_RESULTS = 20

  def search
    term = params[:term].presence
    organisation_ids = Array(params[:organisation_id]).compact_blank.map(&:to_s) - ["0"] # "0" : toutes les organisations

    skip_authorization
    @agents = policy_scope(Agent, policy_scope_class: Agent::AgentPolicy::Scope)
      .active
      .select(:id, :email, :first_name, :last_name)
    @agents = @agents.joins(:roles).where(roles: { organisation_id: organisation_ids }) if organisation_ids.any?
    @agents = term ? @agents.search_by_text(term) : @agents.ordered_by_last_name

    # la jointure peut créer des doublons, et impossible d'utiliser DISTINCT avec pg_search
    @agents = @agents.load.uniq.first(MAX_RESULTS)
  end

  # On s'assure ainsi d'éviter d'accidentellement appeler le code qui gère les logiques d'orga courante
  def current_organisation
    nil
  end

  def pundit_user
    current_agent
  end
end
