class Agents::RdvPlansController < AgentAuthController
  layout "application"
  before_action :find_rdv_plan
  before_action :redirect_to_rdv, if: -> { @rdv_plan.rdv.present? }, except: [:rdv]

  def show
    if current_agent.organisations.any?
      redirect_to @rdv_plan.motif ? next_step_after_motif_path : edit_motif_agents_rdv_plan_path(@rdv_plan)
    else
      redirect_to authenticated_agent_root_path
    end
  end

  def edit_motif
    @motifs = available_motifs(@rdv_plan).ordered_by_name
  end

  def update_motif
    rdv_plan_params = params.require(:rdv_plan).permit(:motif_id)

    @rdv_plan.assign_attributes(rdv_plan_params)
    @rdv_plan.duration_in_minutes = @rdv_plan.motif.default_duration_in_min
    @rdv_plan.lieu_id = nil # Pour éviter de garder un lieu si on passe à un motif qui n'est pas sur place

    authorize(@rdv_plan, :edit?, policy_class: Agent::RdvPlanPolicy)

    if @rdv_plan.save
      redirect_to next_step_after_motif_path
    else
      render "edit_motif"
    end
  end

  def update_agent
    rdv_plan_params = params.require(:rdv_plan).permit(:rdv_agent_id)

    rdv_agent = policy_scope(Agent, policy_scope_class: Agent::AgentPolicy::Scope).active.find(rdv_plan_params[:rdv_agent_id])

    @rdv_plan.update!(rdv_agent:)

    render json: { event_sources: }
  end

  def edit_rdv_preference
    @motif_has_plage_ouvertures = @rdv_plan.motif.plage_ouvertures.not_expired.any?
  end

  def update_rdv_preference
    by_invitation = params.require(:by_invitation) == "true"

    if params[:save_preference] == "1"
      preference = current_agent.rdv_plan_preferences.find_or_initialize_by(oauth_application: @rdv_plan.oauth_application)

      if preference.update(by_invitation:)
        redirect_to creneau_step_path(by_invitation:)
      else
        flash[:error] = preference.errors.full_messages.to_sentence
        redirect_to edit_rdv_preference_agents_rdv_plan_path(@rdv_plan)
      end
    else
      redirect_to creneau_step_path(by_invitation:)
    end
  end

  def destroy_rdv_preference
    by_invitation = params.require(:by_invitation) == "true"

    @rdv_plan.preference&.destroy!

    redirect_to creneau_step_path(by_invitation:)
  end

  def edit_starts_at
    @rdv_plan.starts_at = nil
    @rdv_plan.rdv_agent ||= @rdv_plan.planning_agent
    @motif_has_plage_ouvertures = @rdv_plan.motif.plage_ouvertures.not_expired.any?

    other_agents = policy_scope(Agent, policy_scope_class: Agent::AgentPolicy::Scope)
      .active.merge(@rdv_plan.organisation.agents).ordered_by_last_name.where.not(id: current_agent.id)

    agents = [current_agent] + other_agents

    render locals: { event_sources:, agents:, return_path: return_path_from_creneau_step }
  end

  def update_starts_at
    @rdv_plan.assign_attributes(params.require(:rdv_plan).permit(:starts_at, :rdv_agent_id).merge(by_invitation: false))

    authorize @rdv_plan, :update?, policy_class: Agent::RdvPlanPolicy

    @rdv_plan.save!

    if @rdv_plan.motif.public_office?
      redirect_to edit_lieu_agents_rdv_plan_path(@rdv_plan)
    else
      redirect_to edit_user_agents_rdv_plan_path(@rdv_plan)
    end
  end

  def edit_rdv_invitation
    @next_available_date = @rdv_plan.invitation_next_available_date

    render locals: { return_path: return_path_from_creneau_step }
  end

  def update_rdv_invitation
    @rdv_plan.update!(by_invitation: true, rdv_agent: nil)
    redirect_to edit_user_agents_rdv_plan_path(@rdv_plan)
  end

  def edit_starts_at_and_duration; end

  def update_starts_at_and_duration
    @rdv_plan.update!(params.require(:rdv_plan).permit(:starts_at, :duration_in_minutes))
    if @rdv_plan.motif.public_office?
      redirect_to edit_lieu_agents_rdv_plan_path(@rdv_plan)
    else
      redirect_to edit_user_agents_rdv_plan_path(@rdv_plan)
    end
  end

  def edit_lieu
    render locals: {
      lieux: policy_scope(@rdv_plan.organisation.lieux.enabled, policy_scope_class: Agent::LieuPolicy::Scope),
      event_sources:,
    }
  end

  def update_lieu
    rdv_plan_params = params.require(:rdv_plan).permit(:starts_at, :lieu_id)

    @rdv_plan.assign_attributes(rdv_plan_params)

    authorize(@rdv_plan, :edit?, policy_class: Agent::RdvPlanPolicy)
    if @rdv_plan.save
      redirect_to edit_user_agents_rdv_plan_path(@rdv_plan)
    else
      render "edit_lieu", locals: { event_sources: }
    end
  end

  def edit_user; end

  def create_rdv
    rdv_plan_params = params.require(:rdv_plan)

    # TODO: possible à mettre en commun ?
    participation_attributes = if @rdv_plan.motif.visible_and_notified?
                                 rdv_plan_params.require(:participation).permit(
                                   :send_lifecycle_notifications, :send_reminder_notification
                                 )
                               else
                                 { send_lifecycle_notifications: false, send_reminder_notification: false }
                               end

    @rdv_plan.update_user_and_add_to_organisation!(user_params)

    rdv = @rdv_plan.create_rdv_and_notify(participation_attributes:, pro_connect_access_token: session[:pro_connect_access_token])

    if rdv.persisted?
      flash[:success] = "Le rendez-vous a été créé."
      redirect_to rdv_agents_rdv_plan_path(@rdv_plan)
    else
      flash[:error] = rdv.errors.full_messages.to_sentence
      redirect_to edit_user_agents_rdv_plan_path(@rdv_plan)
    end
  end

  def create_and_send_rdv_invitation
    @rdv_plan.update_user_and_add_to_organisation!(user_params)

    rdv_invitation = @rdv_plan.build_invitation(rdv_invitation_params, pro_connect_access_token: session[:pro_connect_access_token])

    create_and_send_rdv_invitation = CreateAndSendRdvInvitation.new(rdv_invitation)
    if create_and_send_rdv_invitation.call { @rdv_plan.update!(rdv_invitation:) }
      flash[:success] = "L'invitation à prendre rendez-vous a été envoyée à #{@rdv_plan.user.full_name}."
      redirect_to rdv_invitation_agents_rdv_plan_path(@rdv_plan)
    else
      flash[:error] = create_and_send_rdv_invitation.errors.full_messages.to_sentence
      redirect_to edit_user_agents_rdv_plan_path(@rdv_plan, sent_via: rdv_invitation.sent_via)
    end
  end

  def rdv
    @rdv = @rdv_plan.rdv
  end

  def rdv_invitation; end

  private

  def user_params
    params.require(:rdv_plan).require(:user).permit(:email, :phone_number)
  end

  def rdv_invitation_params
    params.require(:rdv_plan).fetch(:rdv_invitation, {}).permit(:sent_via)
  end

  def available_motifs(rdv_plan)
    rdv_plan.planning_agent.organisations.map do |organisation|
      Motif.individuel.available_motifs_for_organisation_and_agent(organisation, rdv_plan.planning_agent)
    end.reduce do |motifs, additional_motifs|
      motifs.or(additional_motifs)
    end
  end

  def find_rdv_plan
    @rdv_plan = RdvPlan.find(params[:id])
    authorize @rdv_plan, :edit?, policy_class: Agent::RdvPlanPolicy
  end

  def redirect_to_rdv
    # TODO: ajouter un flash ici?
    redirect_to rdv_agents_rdv_plan_path(@rdv_plan)
  end

  def next_step_after_motif_path
    return edit_starts_at_agents_rdv_plan_path(@rdv_plan) unless current_agent.feature_enabled?("rdv_invitations")

    preference = @rdv_plan.preference
    preference ? creneau_step_path(by_invitation: preference.by_invitation) : edit_rdv_preference_agents_rdv_plan_path(@rdv_plan)
  end

  def creneau_step_path(by_invitation:)
    by_invitation ? edit_rdv_invitation_agents_rdv_plan_path(@rdv_plan) : edit_starts_at_agents_rdv_plan_path(@rdv_plan)
  end

  def return_path_from_creneau_step
    if current_agent.feature_enabled?("rdv_invitations") && @rdv_plan.preference.nil?
      edit_rdv_preference_agents_rdv_plan_path(@rdv_plan)
    else
      edit_motif_agents_rdv_plan_path(@rdv_plan)
    end
  end

  def pundit_user
    current_agent
  end

  def event_sources
    agent = @rdv_plan.rdv_agent
    organisation = @rdv_plan.organisation

    event_sources = [
      { id: "Rdv",            url: admin_api_agenda_rdvs_path(agent_id: agent.id, organisation_id: organisation.id, format: :json) },
      { id: "Absence",        url: admin_api_agenda_absences_path(agent_id: agent.id, organisation_id: organisation.id, format: :json) },
      { id: "PlageOuverture", url: admin_api_agenda_plage_ouvertures_path(agent_id: agent.id, organisation_id: organisation.id, mixed_with_rdvs: true, format: :json) },
      OffDays.to_full_calendar_array,
    ]
    event_sources.push({ id: "ExternalCalendarEvent", url: admin_api_agenda_external_calendar_events_path(agent_id: agent.id, format: :json) }) if agent.caldav_configured?

    if @rdv_plan.starts_at
      event_sources << [
        {
          title: @rdv_plan.user.full_name,
          start: @rdv_plan.starts_at.as_json,
          end: (@rdv_plan.starts_at + (@rdv_plan.duration_in_minutes || 30).minutes).as_json,
          contrastColor: "white",
          color: "#6a6af4",
        },
      ]
    end

    event_sources
  end
end
