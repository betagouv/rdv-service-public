class Agent < ApplicationRecord
  class SoftDeleteError < StandardError; end

  # Ces colonnes ont été déplacées vers la table outlook_configs.
  # Elles seront supprimées dans une migration ultérieure.
  self.ignored_columns += %w[
    microsoft_graph_token refresh_microsoft_graph_token outlook_disconnect_in_progress
  ]

  # La colonne uid sera supprimée dans une migration ultérieure.
  # DeviseTokenAuth a besoin d'un attribut uid, qui a toujours la même valeur que l'email.
  self.ignored_columns += %w[uid]
  alias_attribute :uid, :email

  include Agent::FeatureFlags
  include Agent::PreloadRoles

  # Mixins
  has_paper_trail(
    only: %w[
      email unconfirmed_email
      first_name last_name
      pro_connect_openid_sub proconnect_siret pro_connect_2fa_active
      invitation_sent_at invitation_accepted_at deleted_at
    ]
  )

  include Outlook::Connectable
  include DeviseInvitable::Inviter
  include WebhookDeliverable
  include FullNameConcern
  include TextSearch

  def self.search_options
    {
      against:
        {
          last_name: "A",
          first_name: "B",
          email: "D",
          id: "D",
        },
      ignoring: :accents,
      using: { tsearch: { prefix: true } },
    }
  end

  devise :invitable, :database_authenticatable, :trackable, :timeoutable,
         :recoverable, :validatable, :confirmable, :async, validate_on_invite: true

  # 2 niveaux de timeouts d'inactivité redondants (le plus petit prend le pas) :
  # - 8 heures côté devise pour ce modèle via timeoutable et timeout_in
  # - 8 heures côté expiration cookie vérifiée par Rails (cf config/application.rb)
  def timeout_in = 8.hours

  # HACK : Ces accesseurs permettent d'utiliser Devise::Models::Trackable mais sans persister les valeurs en base
  attr_accessor :current_sign_in_ip, :last_sign_in_ip, :sign_in_count, :current_sign_in_at

  include DeviseTokenAuth::Concerns::ConfirmableSupport
  include Agent::CustomDeviseTokenAuthUserOmniauthCallbacks
  include StrongPasswordConcern

  # Attributes
  auto_strip_attributes :email, :first_name, :last_name
  normalizes :email, with: ->(email) { email.downcase }
  # on retire les espaces parfois présents dans les SIRET ProConnect
  normalizes :proconnect_siret, with: -> { _1.presence&.gsub(/\s/, "") }

  encrypts :menshen_access_token

  MENSHEN_ACCESS_TOKEN_RENEWAL_DELAY = 1.month

  enum :rdv_notifications_level, {
    all: "all",       # notify of all rdv changes
    others: "others", # notify of changes made by other agents or users
    soon: "soon",     # notify of change (made by others) less than a day before the rdv
    none: "none", # never send rdv notifications
  }, prefix: true

  enum :plage_ouverture_notification_level, {
    all: "all", # notify of all changes
    none: "none", # never send plage_ouverture notifications
  }, prefix: true

  enum :absence_notification_level, {
    all: "all", # notify of all changes
    none: "none", # never send absence notifications
  }, prefix: true

  # Relations
  has_many :agent_services, dependent: :destroy
  has_many :agent_territorial_access_rights, dependent: :destroy
  has_many :api_calls, dependent: :delete_all
  has_many :plage_ouvertures, dependent: :destroy
  has_many :absences, dependent: :destroy
  has_many :agents_rdvs, dependent: :restrict_with_error
  has_many :roles, class_name: "AgentRole", dependent: :destroy
  has_many :territorial_roles, class_name: "AgentTerritorialRole", dependent: :destroy
  has_many :sector_attributions, dependent: :destroy
  has_many :agent_teams, dependent: :destroy
  has_many :referent_assignations, dependent: :destroy # destroy is needed to trigger webhook callbacks
  has_many :instance_exports, dependent: :destroy
  has_many :exports, dependent: :destroy
  has_many :external_calendar_sync_executions, dependent: :delete_all
  has_many :agent_trusted_devices, dependent: :delete_all
  has_many :rdv_plans_as_planner, class_name: "RdvPlan", foreign_key: :planning_agent_id, inverse_of: :planning_agent, dependent: :restrict_with_error
  has_many :rdv_plans_as_rdv_agent, class_name: "RdvPlan", foreign_key: :rdv_agent_id, inverse_of: :rdv_agent, dependent: :restrict_with_error
  has_many :rdv_invitations, foreign_key: :inviting_agent_id, inverse_of: :inviting_agent, dependent: :restrict_with_error
  has_one :territory_creation_request, dependent: :destroy
  has_one :caldav_config, dependent: :destroy

  accepts_nested_attributes_for :roles, :agent_territorial_access_rights

  # Through relations
  has_many :services, through: :agent_services
  has_many :teams, through: :agent_teams
  has_many :lieux, through: :plage_ouvertures
  has_many :rdvs, dependent: :restrict_with_error, through: :agents_rdvs
  has_many :territories, through: :territorial_roles
  has_many :organisations_of_territorial_roles, source: :organisations, through: :territories
  has_many :users, through: :referent_assignations
  has_many :organisations, through: :roles
  has_many :territories_through_organisations, source: :territory, through: :organisations
  has_many :webhook_endpoints, through: :organisations

  # Associations pour être provider d'OAuth
  # On désactive le cop pour inverse_of car les modèles sont gérés dans Doorkeeper, et on ne se sert pas de l'association inverse
  has_many :access_grants, class_name: "Doorkeeper::AccessGrant", foreign_key: :resource_owner_id, dependent: :delete_all # rubocop:disable Rails/InverseOf
  has_many :access_tokens, class_name: "Doorkeeper::AccessToken", foreign_key: :resource_owner_id, dependent: :delete_all # rubocop:disable Rails/InverseOf

  attr_accessor :allow_blank_name

  # Validation
  # Note about validation and Devise:
  # * Invitable#invite! creates the Agent without validation, but validates manually in advance (because we set validate_on_invite to true)
  # * it validates :email (the invite_key) specifically with Devise.email_regexp.
  validates :first_name, presence: true, unless: -> { allow_blank_name || is_an_intervenant? }
  validates :last_name, presence: true, unless: -> { allow_blank_name }

  # Hooks
  before_destroy :prevent_destroy_if_rdvs

  # Scopes
  scope :complete, lambda {
    # Les agents complets sont soit des intervenant qui n'ont pas reçu d'invitation,
    # soit des agents normaux qui ont reçu et accepté leur invitation
    where("invitation_sent_at IS NULL OR invitation_accepted_at IS NOT NULL")
  }
  scope :active, -> { where(deleted_at: nil) }
  scope :with_valid_menshen_access_token, -> { where.not(menshen_access_token: nil).where(menshen_access_token_expires_at: Time.zone.now..) }
  scope :excluding_pending_invitation, lambda {
    where(invitation_sent_at: nil) # permet de ne pas inclure les intervenants & les ProConnectés
      .or(where.not(confirmed_at: nil)) # plus générique que invitation_sent_at, évite les faux négatifs
  }

  ## -

  delegate :name, to: :domain, prefix: true

  def menshen_access_token_needs_renewal?
    menshen_access_token.blank? ||
      menshen_access_token_expires_at.nil? ||
      menshen_access_token_expires_at < MENSHEN_ACCESS_TOKEN_RENEWAL_DELAY.from_now
  end

  def confrere_of?(other_agent)
    services.to_set.intersect?(other_agent.services.to_set) || other_agent.services.none?
  end

  def confreres
    Agent.left_outer_joins(:agent_services).where(agent_services: { service_id: services.select(:id) + [nil] })
  end

  def reverse_full_name_and_service
    services.present? ? "#{reverse_full_name_or_email} (#{services_short_names})" : reverse_full_name
  end

  def full_name_and_service
    services.present? ? "#{full_name_or_email} (#{services_short_names})" : full_name_or_email
  end

  def services_short_names
    services.map(&:short_name).join(", ")
  end

  def complete?
    # Les agents complets sont soit des intervenant qui n'ont pas reçu d'invitation,
    # soit des agents normaux qui ont reçu et accepté leur invitation
    invitation_sent_at.nil? || invitation_accepted_at.present?
  end

  def soft_delete
    raise SoftDeleteError, "agent still has attached orgs: #{organisations.ids.inspect}" if organisations.any?

    transaction do
      absences.destroy_all
      plage_ouvertures.destroy_all
      agent_services.destroy_all
      agent_territorial_access_rights.destroy_all
      territorial_roles.destroy_all
      agent_teams.destroy_all
      referent_assignations.destroy_all
      sector_attributions.destroy_all
      external_calendar_sync_executions.destroy_all
      access_grants.destroy_all
      access_tokens.destroy_all
      exports.destroy_all
      outlook_config&.destroy!

      assign_attributes(
        deleted_at: Time.zone.now,
        email_original: email,
        email: deleted_email
      )
      # On ne veut pas envoyer de notification Devise pour le changement d'adresse email.
      skip_reconfirmation!

      # C'est pas évident de représenter un soft_delete via notre système actuel de webhooks,
      # et si on envoyait un évènement, ça nécessiterait des développements supplémentaires pour RDV Insertion,
      # qui est le seul service qui consomme des webhooks sur les agents
      self.skip_webhooks = true

      save(validate: false)
    end
  end

  def deleted_email
    "agent_#{id}@deleted.rdv-solidarites.fr"
  end

  def active_for_authentication?
    super && !deleted_at
  end

  def inactive_message
    deleted_at ? :deleted_account : super
  end

  def soft_deleted?
    deleted_at.present?
  end

  def name_for_paper_trail
    "[Agent] #{full_name} (id=#{id})"
  end

  def self.agent_from_whodunnit(whodunnit)
    return unless whodunnit&.starts_with?("[Agent]")
    return unless whodunnit.include?("(id=")

    id = whodunnit.match(/\(id=(\d+)\)/)[1]
    Agent.find_by(id:)
  end

  def role_in_organisation(organisation)
    roles.find_by(organisation: organisation)
  end

  def admin_orgs
    organisations.merge(roles.where(access_level: AgentRole::ACCESS_LEVEL_ADMIN))
  end

  def agent_accueil_orgs
    organisations.merge(roles.where(agent_accueil: true))
  end

  def basic_orgs
    organisations.merge(roles.where(access_level: AgentRole::ACCESS_LEVEL_BASIC))
  end

  def admin_roles_of_basic_orgs
    AgentRole.where(access_level: AgentRole::ACCESS_LEVEL_ADMIN, organisation_id: basic_orgs.select(:id))
  end

  def multiple_organisations_access?
    organisations.many?
  end

  def admin_in_organisation?(organisation)
    access_level_in(organisation) == AgentRole::ACCESS_LEVEL_ADMIN
  end

  def agent_accueil_in_organisation?(organisation)
    role_in_organisation(organisation)&.agent_accueil?
  end

  def access_level_in(organisation_or_id)
    organisation_id = organisation_or_id.respond_to?(:id) ? organisation_or_id.id : organisation_or_id

    if roles.loaded?
      roles.find { _1.organisation_id == organisation_id }&.access_level
    else
      roles.where(organisation_id:).pick(:access_level)
    end
  end

  def territorial_admin_in?(territory)
    territorial_roles.exists?(territory: territory)
  end

  def participates_in?(rdv)
    if rdv.agents_rdvs.loaded?
      rdv.agents_rdvs.map(&:agent_id).include?(id)
    else
      rdv.agents_rdvs.exists?(agent_id: id)
    end
  end

  def access_rights_for_territory(territory)
    agent_territorial_access_rights.find_by(territory: territory)
  end

  def update_unknown_past_rdv_count!
    update_column(:unknown_past_rdv_count, rdvs.a_renseigner.count) if persisted?
  end

  # This method is called when calling #current_agent on a controller action that is automatically generated
  # by the devise_token_auth gem. It can happen since these actions inherits from ApplicationController (see PR #1933).
  # We monkey-patch it for it not to raise.
  def self.dta_find_by(_attrs = {})
    nil
  end

  def self.with_online_reservations_at(date)
    plage_ouvertures_scope = PlageOuverture
      .where(created_at: ..date)
      .in_range(date..)
      .bookable_by_everyone_or_bookable_by_invited_users
    agents_with_open_plage = joins(:plage_ouvertures).merge(plage_ouvertures_scope)

    rdv_collectif_scope = Rdv
      .collectif
      .where(created_at: ..date)
      .bookable_by_everyone_or_bookable_by_invited_users
    agents_with_open_rdv_collectif = joins(:rdvs).merge(rdv_collectif_scope)

    where_id_in_subqueries([agents_with_open_plage, agents_with_open_rdv_collectif])
  end

  def to_s
    "#{first_name} #{last_name}"
  end

  # This is the main toggle to enable or disable features for Conseillers Numériques (cnfs)
  # TODO: As the usage of this toggle grows, we might need to rethink it, and see if these changes
  # should be done via configuration, or something else
  def conseiller_numerique?
    services.any?(&:conseiller_numerique?)
  end

  def domain
    @domain ||= if organisations.where(verticale: :rdv_aide_numerique).any?
                  Domain::RDV_AIDE_NUMERIQUE
                elsif organisations.where(verticale: :rdv_etat).any?
                  Domain::RDV_SERVICE_PUBLIC_ETAT
                elsif organisations.where(verticale: :rdv_mairie).any?
                  Domain::RDV_SERVICE_PUBLIC
                else
                  Domain.default_domain_for_current_instance
                end
  end

  def prevent_destroy_if_rdvs
    if rdvs.any?
      errors.add(:base, "Un agent ne peut pas être définitivement supprimé si il a des RDVs")
      throw :abort
    end
  end

  def possible_duplicate_organisations
    possible_duplicate_organisations_by_email_domain + possible_duplicate_organisations_by_siret
  end

  def possible_duplicate_organisations_by_email_domain
    email_domain = email.split("@").last
    Organisation.joins(:agents).where("agents.email ilike ?", "%@#{email_domain}").distinct
  end

  def possible_duplicate_organisations_by_siret
    return Organisation.none if proconnect_siret.blank?

    Organisation.joins(:agents).where(agents: { proconnect_siret: proconnect_siret }).distinct
  end

  def lagaufre_access?
    email.include?(".gouv.fr")
  end

  def caldav_configured?
    caldav_config.present?
  end
end
