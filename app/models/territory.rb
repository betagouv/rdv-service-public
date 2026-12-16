class Territory < ApplicationRecord
  has_paper_trail

  DEPARTEMENTS_NAMES = CSV.read(Rails.root.join("lib/assets/departements_fr.csv"), headers: :first_row)
    .to_h { [_1["number"], _1["name"]] }.freeze

  SPECIAL_NAMES = [
    CNFS_NAME = "Conseillers Numériques".freeze,
    VISIOPLAINTE_NAME = "Visioplainte".freeze,
  ].freeze
  CN_DEPARTEMENT_NUMBER = "CN".freeze

  # Délais de suppression automatique du contexte proposés dans la configuration de l'espace (en mois), avec leur libellé
  RDV_CONTEXT_DELETION_DELAY_LABELS = {
    0 => "immédiatement après le RDV",
    1 => "1 mois après le RDV",
    2 => "2 mois après le RDV",
    3 => "3 mois après le RDV",
    6 => "6 mois après le RDV",
    12 => "1 an après le RDV",
    24 => "2 ans après le RDV",
  }.freeze

  # Attributes
  auto_strip_attributes :name

  enum :sms_provider, {
    netsize: "netsize",
    send_in_blue: "send_in_blue",
    contact_experience: "contact_experience",
    sfr_mail2sms: "sfr_mail2sms",
    clever_technologies: "clever_technologies",
    orange_contact_everyone: "orange_contact_everyone",
  }, prefix: true

  # Relations
  has_many :teams, dependent: :destroy
  has_many :organisations, dependent: :destroy
  has_many :sectors, dependent: :restrict_with_error
  has_many :roles, class_name: "AgentTerritorialRole", dependent: :delete_all
  has_many :agent_territorial_access_rights, dependent: :destroy
  has_many :territory_services, dependent: :destroy
  has_and_belongs_to_many :motif_categories
  has_many :territory_tags, dependent: :destroy
  belongs_to :operator, optional: true

  # Through relations
  has_many :organisations_agents, -> { distinct }, through: :organisations, source: :agents
  has_many :admin_agents, through: :roles, source: :agent
  has_many :zones, through: :sectors
  has_many :motifs, through: :organisations
  has_many :rdvs, through: :organisations
  has_many :receipts, through: :organisations
  has_many :user_profiles, through: :organisations
  has_many :users, -> { distinct }, through: :user_profiles
  has_many :services, through: :territory_services
  has_many :tags, through: :territory_tags

  # Validations
  validates :departement_number, length: { maximum: 3 }, if: -> { departement_number.present? }
  validates :siret, format: { with: /\A\d{14}\z/, message: "doit contenir exactement 14 chiffres" }, allow_blank: true
  validates :context_deletion_delay_in_months, inclusion: { in: RDV_CONTEXT_DELETION_DELAY_LABELS.keys }

  validate do
    if name_changed? && name_was.in?(SPECIAL_NAMES)
      errors.add(:name, "Le nom de cet espace lui donne des propriétés particulières et ne peut donc pas être changé")
    end
  end
  validate do
    if name_changed? && name.in?(SPECIAL_NAMES)
      errors.add(:name, "Ce nom ne peut pas être utilisé")
    end
  end

  # Hooks
  before_create :fill_name_for_departements
  before_save { self.departement_number ||= "" }
  after_update_commit :refresh_agents_sensitive_account, if: :saved_change_to_force_2fa_for_agents?

  # Scopes
  scope :with_upcoming_rdvs, lambda {
    where(id: Organisation.with_upcoming_rdvs.distinct.select(:territory_id))
  }
  scope :ordered_by_name, -> { order(Arel.sql("unaccent(LOWER(territories.name))")) }
  scope :visioplainte, -> { where(name: VISIOPLAINTE_NAME) }

  ## -

  OPTIONAL_RDV_FIELD_TOGGLES = {
    enable_context_field: :context,
  }.freeze

  OPTIONAL_RDV_WAITING_ROOM_FIELD_TOGGLES = {
    enable_waiting_room_mail_field: :mail_to_agent,
    enable_waiting_room_color_field: :change_rdv_color,
  }.freeze

  SOCIAL_FIELD_TOGGLES = {
    enable_caisse_affiliation_field: :caisse_affiliation,
    enable_affiliation_number_field: :affiliation_number,
    enable_family_situation_field: :family_situation,
    enable_number_of_children_field: :number_of_children,
    enable_case_number: :case_number,
    enable_address_details: :address_details,
  }.freeze

  OPTIONAL_FIELD_TOGGLES = {
    enable_address_field: :address,
    enable_notes_field: :annotation_content,
    enable_logement_field: :logement,
    enable_birth_date_field: :birth_date,
  }.merge(SOCIAL_FIELD_TOGGLES).freeze

  # Nous voulons permettre à tous les espaces d'activer ou non ces champs, qualifiés de "légitimes"
  # En revanche, les autres champs listés ci-dessus sont considérés comme "legacy" et seulement
  # affichés aux espaces qui les avaient déjà activés.
  legitimate_toggle_keys = %i[enable_birth_date_field enable_address_field enable_address_details enable_case_number]
  LEGITIMATE_TOGGLES = OPTIONAL_FIELD_TOGGLES.slice(*legitimate_toggle_keys).freeze
  LEGACY_TOGGLES = OPTIONAL_FIELD_TOGGLES.except(*legitimate_toggle_keys).freeze

  def to_s = name

  def cn?
    name == CNFS_NAME
  end

  def sectorized?
    sectors.joins(:attributions).any? && motifs.active.sectorized.any?
  end

  def any_motifs_opened_for_prescription?
    motifs.bookable_by_everyone_or_agents_and_prescripteurs_or_invited_users.exists?
  end

  def any_social_field_enabled?
    attributes.symbolize_keys.slice(*SOCIAL_FIELD_TOGGLES.keys).values.any?
  end

  def any_legacy_fields_enabled?
    attributes.symbolize_keys.slice(*LEGACY_TOGGLES.keys).values.any?
  end

  def name_in_stats
    if name.present?
      [name, departement_number.presence].compact.join(" - ")
    else
      organisations.first&.name || "Espace archivé"
    end
  end

  def name_for_agent
    name.presence || "votre espace"
  end

  def waiting_room_enabled?
    OPTIONAL_RDV_WAITING_ROOM_FIELD_TOGGLES.keys.any? do |waiting_room_field|
      send(waiting_room_field)
    end
  end

  def department_name
    DEPARTEMENTS_NAMES[departement_number]
  end

  def add_ants_motif_categories
    MotifCategory.ants_categories.each do |category|
      motif_categories << category unless motif_categories.include?(category)
    end
  end

  private

  def fill_name_for_departements
    return if name.present? || departement_number.blank?

    self.name = DEPARTEMENTS_NAMES[departement_number]
  end

  def refresh_agents_sensitive_account
    Territories::RefreshAgentsSensitiveAccountJob.perform_later(self)
  end
end
