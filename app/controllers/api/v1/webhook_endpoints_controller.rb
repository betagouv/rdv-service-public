class Api::V1::WebhookEndpointsController < Api::V1::AgentAuthBaseController
  before_action :set_webhook_endpoint, only: %i[update]
  before_action :set_organisation, only: %i[index create update]

  def index
    webhook_endpoints = policy_scope(WebhookEndpoint, policy_scope_class: Agent::WebhookEndpointPolicy::Scope)
      .where(organisation_id: params[:organisation_id])
      .order(:id) # to avoid randomness and flaky specs
    webhook_endpoints = webhook_endpoints.where(target_url: params[:target_url]) if params[:target_url].present?
    render_collection(webhook_endpoints)
  end

  def create
    create_permitted_params = params.permit(:target_url, :secret, :organisation_id, subscriptions: [])
    remove_rdv_invitation_subscription_unless_feature_enabled(create_permitted_params)

    @webhook_endpoint = WebhookEndpoint.new(create_permitted_params.merge(oauth_application: doorkeeper_token&.application))
    authorize(@webhook_endpoint, policy_class: Agent::WebhookEndpointPolicy)

    @webhook_endpoint.save!
    TriggerWebhookJob.perform_later(@webhook_endpoint.id) unless trigger_disabled?
    render_record @webhook_endpoint
  end

  def update
    update_permitted_params = params.permit(:target_url, :secret, subscriptions: [])
    remove_rdv_invitation_subscription_unless_feature_enabled(update_permitted_params)

    @webhook_endpoint.update!(update_permitted_params)
    TriggerWebhookJob.perform_later(@webhook_endpoint.id) unless trigger_disabled?
    render_record @webhook_endpoint
  end

  private

  # Temporaire : à retirer quand la feature rdv_invitations sera ouverte à tous
  def remove_rdv_invitation_subscription_unless_feature_enabled(permitted_params)
    if permitted_params[:subscriptions] && !current_agent.feature_enabled?("rdv_invitations")
      permitted_params[:subscriptions] -= ["rdv_invitation"]
    end
  end

  def trigger_disabled?
    params[:trigger].present? && params[:trigger] == false
  end

  def set_webhook_endpoint
    @webhook_endpoint = policy_scope(WebhookEndpoint, policy_scope_class: Agent::WebhookEndpointPolicy::Scope).find(params[:id])
    authorize(@webhook_endpoint, policy_class: Agent::WebhookEndpointPolicy)
  end

  def set_organisation
    @organisation = Organisation.find(params[:organisation_id])
  end

  def pundit_user
    current_agent
  end
end
