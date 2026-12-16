class Api::V1::RdvInvitationsController < Api::V1::AgentAuthBaseController
  before_action :normalize_include_param, only: %i[index]

  def index
    rdv_invitations = policy_scope(RdvInvitation, policy_scope_class: Agent::RdvInvitationPolicy::Scope)
      .includes(:inviting_agent, :lieu, motif: :motif_category, user: :external_references)

    if params[:user_external_id].present?
      rdv_invitations = rdv_invitations.joins(user: :external_references)
        .where(external_references: { oauth_application: doorkeeper_token&.application, external_id: params[:user_external_id] })
    end

    render_collection(rdv_invitations.order(:id), options: { oauth_application_id: doorkeeper_token&.application_id })
  end

  private

  def pundit_user
    current_agent
  end
end
