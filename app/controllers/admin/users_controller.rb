class Admin::UsersController < AgentAuthController
  respond_to :html, :json

  before_action :set_organisation, only: %i[new create]
  before_action :set_user, except: %i[index search new create link_to_organisation]

  PERMITTED_ATTRIBUTES = %i[
    id
    first_name last_name birth_name email phone_number
    birth_date caisse_affiliation affiliation_number
    address post_code city_code city_name
    family_situation number_of_children
    notify_by_sms notify_by_email
    case_number address_details
    logement ants_pre_demande_number
  ].freeze

  PERMITTED_NESTED_ATTRIBUTES = {
    agent_ids: [],
  }.freeze

  def index
    agent_id = params[:agent_id]
    search_params = params[:search]

    @search_needed = agent_id.blank? && search_params.blank?

    @users = policy_scope(User, policy_scope_class: Agent::UserPolicy::Scope)

    @users = @users.none if @search_needed
    @users = @users.merge(Agent.find(agent_id).users) if agent_id.present?
    @users = @users.search_by_text(search_params) if search_params.present?
    @users = @users.ordered_by_last_name.page(page_number)
    @users = @users.includes(:responsible)
    @users.load # Ce préchargement permet d'éviter de déclencher des requêtes inutiles depuis la vue
  end

  def search
    users = policy_scope(User, policy_scope_class: Agent::UserPolicy::Scope).where.not(id: params[:exclude_ids]).limit(20)
    @users = search_params[:term].present? ? users.search_by_text(search_params[:term]) : users.none
    skip_authorization
  end

  def new
    @role = params[:role] if params[:role]
    @user = User.new
    @user.user_profiles.build(organisation: current_organisation)
    @user.responsible = policy_scope(User, policy_scope_class: Agent::UserPolicy::Scope).find(params[:responsible_id]) if params[:responsible_id].present?
    prepare_new
    authorize(@user, policy_class: Agent::UserPolicy)
    @user_form = user_form_object
    respond_modal_with @user_form
  end

  def create
    prepare_create
    authorize(@user, policy_class: Agent::UserPolicy)
    user_persisted = @user_form.save(annotation_content: params.dig(:user, :annotation_content), current_territory:)

    prepare_new unless user_persisted

    if from_modal?
      respond_modal_with @user_form, location: add_query_string_params_to_url(modal_return_location, "user_ids[]": @user.id, modal: true)
    elsif user_persisted
      redirect_to admin_organisation_user_path(@organisation, @user), flash: { success: "L'usager a été créé." }
    else
      render :new
    end
  end

  def show
    @participations = @user.participations.where(rdv: policy_scope(Rdv, policy_scope_class: Agent::RdvPolicy::Scope).merge(@user.rdvs))
    @referent_agents = policy_scope(@user.referent_agents, policy_scope_class: Agent::AgentPolicy::Scope).includes(:services)
    respond_modal_with @user if from_modal?
  end

  def edit
    @user_form = user_form_object
    respond_modal_with @user_form if from_modal?
  end

  def update
    @user.assign_attributes(user_params)
    @user_form = user_form_object
    user_updated = @user_form.save(annotation_content: params.dig(:user, :annotation_content), current_territory:)
    if from_modal?
      respond_modal_with @user_form, location: modal_return_location
    elsif user_updated
      redirect_to admin_organisation_user_path(current_organisation, @user), flash: { success: "L'usager a été modifié" }
    else
      render :edit
    end
  end

  def responsible_candidates
    term = params[:term].to_s.strip
    @candidates = policy_scope(User, policy_scope_class: Agent::UserPolicy::Scope).where.not(id: @user.id)
    # Lors d'un rattachement, on ne propose pas les proches pour éviter les chaînes de responsabilité
    @candidates = @candidates.responsible if @user.responsible?
    @candidates = term.present? ? @candidates.search_by_text(term).limit(5) : User.none
    @term = term
  end

  def change_responsible
    new_responsible = policy_scope(User, policy_scope_class: Agent::UserPolicy::Scope).where.not(id: @user.id).find_by(id: params[:responsible_id])
    attaching = @user.responsible?

    if new_responsible.nil?
      flash[:error] = "Vous n'avez pas accès à cet usager."
    elsif attaching && @user.relatives.any?
      flash[:error] = "#{@user.full_name} a des proches et ne peut donc pas être rattaché à un responsable."
    elsif attaching && new_responsible.relative?
      flash[:error] = "#{new_responsible.full_name} a déjà un responsable et ne peut donc pas être responsable."
    elsif @user.update(responsible: new_responsible)
      flash[:success] = if attaching
                          "#{@user.full_name} est maintenant rattaché à #{new_responsible.full_name}."
                        else
                          "Le responsable de #{@user.full_name} est maintenant #{new_responsible.full_name}."
                        end
    else
      flash[:error] = @user.errors.full_messages.to_sentence
    end
    redirect_to admin_organisation_user_path(current_organisation, @user)
  end

  def detach_from_responsible
    former_responsible = @user.responsible
    contact_params = params.permit(:email, :phone_number)

    if contact_params.values.all?(&:blank?)
      flash[:error] = "Veuillez saisir une adresse e-mail ou un numéro de téléphone."
    elsif @user.update(contact_params.to_h.merge(responsible: nil))
      flash[:success] = "#{@user.full_name} n’est plus rattaché à #{former_responsible.full_name}."
    else
      flash[:error] = @user.errors.full_messages.to_sentence
    end
    redirect_to admin_organisation_user_path(current_organisation, @user)
  end

  def destroy
    if @user.can_be_soft_deleted_from_organisation?(current_organisation)
      @user.soft_delete!(current_organisation)
      flash[:notice] = "L’usager a été supprimé."
    else
      flash[:error] = I18n.t("users.can_not_delete_because_has_future_rdvs")
    end

    if @user.relative?
      redirect_to admin_organisation_user_path(current_organisation, @user.responsible)
    else
      redirect_to admin_organisation_users_path(current_organisation)
    end
  end

  def link_to_organisation
    @user = User.find(params.require(:id))

    # On fait un appel à Pundit.authorize parce que le pundit_user est un AgentOrganisationContext
    Pundit.authorize(current_agent, current_organisation, :show?, policy_class: Agent::OrganisationPolicy)
    skip_authorization

    matching_user_id = Redis.with_connection { _1.get("link_to_organisation:secure_key:#{params[:secure_key]}") }
    unless matching_user_id == @user.id.to_s
      raise Pundit::NotAuthorizedError, "Can't import user: invalid secure key"
    end

    flash[:success] = "L'usager a été associé à votre organisation." if @user.add_organisation(current_organisation)

    if from_modal?
      redirect_to add_query_string_params_to_url(modal_return_location, "user_ids[]": @user.id)
    else
      redirect_to admin_organisation_user_path(current_organisation, @user), flash: { success: "L'usager a été créé." }
    end
  end

  private

  def modal_return_location
    params[:return_location].presence || request.referer
  end

  def prepare_new
    return unless @user.responsible.nil?

    @user.responsible = User.new
  end

  def prepare_create
    @user = User.new(user_params.merge(created_through: "agent_creation"))
    @user.responsible.created_through = "agent_creation" if @user.responsible&.new_record?
    @user_form = user_form_object
    @user.user_profiles.build(organisation: current_organisation)
    @organisation = current_organisation
  end

  def user_params
    params.require(:user).permit(
      *PERMITTED_ATTRIBUTES,
      :responsible_id,
      **PERMITTED_NESTED_ATTRIBUTES,
      responsible_attributes: [PERMITTED_ATTRIBUTES, { **PERMITTED_NESTED_ATTRIBUTES }]
    )
  end

  def user_form_object
    Admin::UserForm.new(
      @user,
      current_organisation:,
      ignore_benign_errors: params.dig(:user, :ignore_benign_errors),
      view_locals: {
        from_modal: from_modal?,
        return_location: params[:return_location],
      }
    )
  end

  def index_params
    @index_params ||= params.permit(:organisation_id, :agent_id, :search)
  end

  def search_params
    @search_params ||= params.permit(:term)
  end

  def set_user
    @user = User.unscoped.find(params[:id])
    if @user.deleted_at.present?
      redirect_to admin_organisation_users_path(current_organisation.id), flash: { error: "L’usager a été supprimé" }
      return
    end

    authorize(@user, policy_class: Agent::UserPolicy)
  end
end
