class Users::RdvWizardStepsController < UserAuthController
  layout "application_base"

  # Pour éviter qu'un attaquant puisse saturer des agendas, mais en gênant le moins possible des véritables usagers
  # qui ont peut-être besoin de réessayer plusieurs fois avant de prendre un ou plusieurs rendez-vous.
  MAX_TRIES_PER_IP_PER_HOUR = 30
  rate_limit to: MAX_TRIES_PER_IP_PER_HOUR, within: 1.hour, only: :create, by: -> { request.remote_ip }, with: :display_rate_limit_error

  RDV_PERMITTED_PARAMS = [:starts_at, :motif_id, :context, { user_ids: [] }].freeze

  EXTRA_PERMITTED_PARAMS = [
    *WebSearchContext::ADDRESS_SELECTION_PARAMS,
    :lieu_id, :where, :rdv_collectif_id, :user_selected_organisation_id,
    :public_link_organisation_id, :preselected_motif, :duration, :ants_pre_demandes_count,
    { organisation_ids: [], referent_ids: [], external_organisation_ids: [] },
  ].freeze

  before_action :set_skip_proches_step

  include RestrictedAuthConcern

  def new
    @rdv_builder = Users::RdvBuilder.new(current_user, query_params)
    @rdv = @rdv_builder.rdv
    if creneau_unavailable?
      redirect_to_prendre_rdv_path
      return
    end
    return if prevent_if_proconnect_restriction_not_respected

    @rdv_booking_form = Users::RdvBookingForm.new(user: current_user, rdv_builder: @rdv_builder, domain: current_domain)
    authorize(@rdv_booking_form, policy_class: User::RdvBookingPolicy)
  end

  def create
    @rdv_builder = Users::RdvBuilder.new(current_user, rdv_params)
    @rdv = @rdv_builder.rdv
    @rdv_booking_form = Users::RdvBookingForm.new(
      user: current_user, rdv_builder: @rdv_builder, domain: current_domain,
      user_attributes: user_params[:user].to_h.symbolize_keys,
      selected_users: params[:selected_users]
    )
    if creneau_unavailable?
      redirect_to_prendre_rdv_path
      return
    end

    authorize(@rdv_booking_form, policy_class: User::RdvBookingPolicy)

    # On fait l'appel à AMI en synchrone pour mettre à jour le profil avant d'envoyer les notifications
    if params[:user].key?(:notify_by_ami)
      UserAmiProfile.update_notify_by_ami(current_user, params[:user][:notify_by_ami].to_boolean, synchronous: true)
    end
    if @rdv_booking_form.save
      flash[:success] = (@rdv_booking_form.collectif? ? "Participation confirmée" : t("users.rdvs.create.rdv_confirmed"))

      RestrictedAuthSessionState.allow_access_to_rdv!(session, rdv_id: @rdv_booking_form.rdv.id)
      redirect_to users_rdv_path(@rdv_booking_form.rdv)
    else
      flash[:error] = "Une erreur a empêché la confirmation de votre RDV"
      render :new
    end
  end

  private

  def prevent_if_proconnect_restriction_not_respected
    if @rdv.motif&.organisation&.online_booking_only_proconnect? && current_user.pro_connect_openid_sub.blank?
      skip_authorization
      flash[:error] = "Ce motif de rendez-vous est réservé aux professionnels. " \
                      "Si vous êtes un professionnel et que vous souhaitez prendre rendez-vous, merci de vous déconnecter et de recommencer votre demande en utilisant ProConnect."
      redirect_back(fallback_location: root_path)
    end
  end

  protected

  # On ne propose pas de prendre RDV pour un proche si :
  # - l'usager est invité (c'est lui qui est concerné)
  # - l'usager est connecté via ProConnect (professionnel)
  def set_skip_proches_step
    @skip_proches_step = current_user.signed_in_with_restricted_auth_token? || current_user.pro_connect_openid_sub
  end

  def rdv_params
    params.require(:rdv).permit(*RDV_PERMITTED_PARAMS).merge(params.permit(*EXTRA_PERMITTED_PARAMS))
  end

  def query_params
    params.permit(*RDV_PERMITTED_PARAMS, *EXTRA_PERMITTED_PARAMS)
  end

  def user_params_permitted_keys
    keys = [
      :first_name,
      :last_name,
      :birth_name,
      :phone_number,
      :birth_date,
      :address,
      :caisse_affiliation,
      :affiliation_number,
      :family_situation,
      :number_of_children,
      :notify_by_email,
      :notify_by_sms,
      :ants_pre_demande_number,
      :ignore_benign_errors,
      { relatives_attributes: %i[id first_name last_name birth_date ants_pre_demande_number] },
    ]
    keys << :email if current_user.can_change_email_without_confirmation?
    keys
  end

  def user_params
    params.permit(user: user_params_permitted_keys)
  end

  def creneau_unavailable?
    !@rdv_builder.creneau || !@rdv_builder.rdv.remaining_seats?
  end

  def redirect_to_prendre_rdv_path
    flash[:error] = "Ce créneau n'est plus disponible. Veuillez en sélectionner un autre."
    skip_authorization
    redirect_to prendre_rdv_path(@rdv_builder.to_query_for_search_redirection)
  end

  def display_rate_limit_error
    @rdv_builder = Users::RdvBuilder.new(current_user, query_params)
    @rdv = @rdv_builder.rdv

    @rdv_booking_form = Users::RdvBookingForm.new(user: current_user, rdv_builder: @rdv_builder, domain: current_domain)
    authorize(@rdv_booking_form, policy_class: User::RdvBookingPolicy)
    flash[:error] =
      "Trop de rendez-vous ont été pris depuis votre adresse IP dans l'heure écoulée. Vous pouvez réessayer dans une heure. Si vous pensez qu'il s'agit d'une erreur, contactez le support."
    render :new
  end
end
