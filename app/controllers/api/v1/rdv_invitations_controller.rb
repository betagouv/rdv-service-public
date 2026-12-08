class Api::V1::RdvInvitationsController < Api::V1::AgentAuthBaseController
  before_action :normalize_include_param, only: %i[index]

  def index
    rdv_invitations = policy_scope(RdvInvitation, policy_scope_class: Agent::RdvInvitationPolicy::Scope)

    if params[:include].is_a?(Array)
      rdv_invitations = rdv_invitations.includes(motif: :motif_category) if "motif".in?(params[:include])
      rdv_invitations = rdv_invitations.includes(:lieu) if "lieu".in?(params[:include])
      rdv_invitations = rdv_invitations.includes(:inviting_agent) if "inviting_agent".in?(params[:include])
      rdv_invitations = rdv_invitations.includes(:user) if "user".in?(params[:include])
    end

    if params[:user_external_id].present?
      rdv_invitations = rdv_invitations.joins(user: :external_references)
        .where(external_references: { oauth_application: doorkeeper_token&.application, external_id: params[:user_external_id] })
    end

    render_collection(rdv_invitations.order(:id), options: params.permit(include: []))
  end

  private

  def normalize_include_param
    if params[:include].is_a?(String)
      params[:include] = params[:include].split(",")
    end
  end

  def pundit_user
    current_agent
  end
end
