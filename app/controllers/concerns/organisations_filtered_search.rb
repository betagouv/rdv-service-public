# Utilitaires partagés par les endpoints JSON qui alimentent, à la demande, les filtres
# (lieux, motifs…) de la liste des RDV.
module OrganisationsFilteredSearch
  extend ActiveSupport::Concern

  included do
    respond_to :json
  end

  private

  # Les ids d'organisations passés en paramètres sont toujours restreints à celles auxquelles l'agent a accès
  def searchable_organisation_ids
    ids = Array(params[:organisation_id]).compact_blank.map(&:to_s) - ["0"]
    accessible = Agent::OrganisationPolicy::Scope.apply(current_agent, Organisation)
    accessible = accessible.where(id: ids) if ids.any?
    accessible.select(:id)
  end

  # On s'assure ainsi d'éviter d'accidentellement appeler le code qui gère les logiques d'orga courante
  def current_organisation
    nil
  end

  def pundit_user
    current_agent
  end
end
