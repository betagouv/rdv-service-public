class Admin::Territories::WebhookEndpointsController < Admin::Territories::BaseController
  before_action :set_webhook_endpoint, only: %i[edit update destroy]
  before_action :set_available_subscriptions, only: %i[new create edit update]

  def index
    @webhooks = policy_scope(WebhookEndpoint, policy_scope_class: Agent::WebhookEndpointPolicy::Scope)
      .where(organisation: current_territory.organisations)
  end

  def new
    @webhook = WebhookEndpoint.new
    authorize(@webhook, policy_class: Agent::WebhookEndpointPolicy)
  end

  def create
    @webhook = WebhookEndpoint.new(webhook_endpoint_params)
    authorize(@webhook, policy_class: Agent::WebhookEndpointPolicy)
    if @webhook.save
      redirect_to admin_territory_webhook_endpoints_path(current_territory)
    else
      render :new
    end
  end

  def edit; end

  def update
    update_params = webhook_endpoint_params[:secret] == @webhook.partially_hidden_secret ? webhook_endpoint_params.except(:secret) : webhook_endpoint_params

    @webhook.assign_attributes(update_params)

    authorize(@webhook, policy_class: Agent::WebhookEndpointPolicy)

    if @webhook.save
      redirect_to admin_territory_webhook_endpoints_path(current_territory)
    else
      render :new
    end
  end

  def destroy
    @webhook.destroy
    redirect_to admin_territory_webhook_endpoints_path(current_territory)
  end

  private

  def webhook_endpoint_params
    permitted_params = params.require(:webhook_endpoint).permit(
      :target_url, :secret, :organisation_id, subscriptions: []
    )
    # Temporaire : à retirer quand la feature rdv_invitations sera ouverte à tous
    if permitted_params[:subscriptions] && !current_agent.feature_enabled?("rdv_invitations")
      permitted_params[:subscriptions] -= ["rdv_invitation"]
    end
    permitted_params
  end

  def set_available_subscriptions
    @available_subscriptions = WebhookEndpoint::ALL_SUBSCRIPTIONS
    # Temporaire : à retirer quand la feature rdv_invitations sera ouverte à tous
    @available_subscriptions -= ["rdv_invitation"] unless current_agent.feature_enabled?("rdv_invitations")
  end

  def set_webhook_endpoint
    @webhook = WebhookEndpoint.find(params[:id])
    authorize(@webhook, policy_class: Agent::WebhookEndpointPolicy)
  end
end
