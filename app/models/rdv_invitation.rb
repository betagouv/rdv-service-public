class RdvInvitation < ApplicationRecord
  has_paper_trail

  encrypts :token, deterministic: true

  enum :sent_via, { email: "email", sms: "sms" }, prefix: true

  # Relations
  belongs_to :inviting_agent, class_name: "Agent"
  belongs_to :user
  belongs_to :motif
  belongs_to :lieu, optional: true
  belongs_to :rdv, optional: true

  has_one :rdv_plan, dependent: :destroy
  has_many :receipts, dependent: :nullify

  # Delegates
  delegate :organisation, to: :motif

  # Hooks
  before_create :set_token

  # Validation
  # Seulement à la création : l'usager peut changer ses coordonnées après l'envoi sans bloquer la prise de rdv
  validate :user_can_be_notified, on: :create
  validate :validate_phone_number_present_for_motif_by_phone, on: :create

  # Not yet supported
  validate :user_cannot_be_relative
  validate :motif_is_supported

  scope :pending, -> { where(rdv_id: nil, cancelled: false) }

  def creneaux_search(starts_at)
    @creneaux_search ||= CreneauxSearch::ForUser.new(
      motif: motif,
      lieu: lieu,
      user: user,
      date_range: starts_at..(starts_at + 6.days)
    )
  end

  def next_available_date
    creneaux_search(Time.zone.now).next_availability&.starts_at&.to_date
  end

  def create_rdv_and_notify(starts_at:)
    if rdv.present?
      errors.add(:base, "Un rendez-vous a déjà été pris pour cette invitation.")
      return
    end

    if cancelled?
      errors.add(:base, "Cette invitation a été annulée, il n'est pas possible de prendre ce rendez-vous.")
      return
    end

    creneau = creneaux_search(starts_at).creneaux.first

    if creneau.nil?
      errors.add(:base, "Ce créneau n'est plus disponible. Veuillez en sélectionner un autre.")
      return
    end

    RdvInvitation.transaction do
      rdv = Rdv.create(
        motif:, organisation:, starts_at:, visio_url_custom:,
        lieu: creneau.lieu,
        ends_at: starts_at + motif.default_duration_in_min.minutes,
        agents: [creneau.agent],
        users: [user],
        created_by: user
      )

      if rdv.persisted?
        if rdv_plan.present?
          rdv_plan.update(rdv_id: rdv.id)
        end

        update(rdv: rdv)
        Notifiers::RdvCreated.perform_with(rdv, user)
      end
    end

    rdv
  end

  private

  def user_can_be_notified
    if sent_via_sms? && !user.phone_number_mobile?
      errors.add(:base, "#{user.full_name} n'a pas de numéro de mobile, et ne peut donc pas recevoir d'invitation par SMS.")
    elsif sent_via_email? && user.email.blank?
      errors.add(:base, "#{user.full_name} n'a pas d'adresse email, et ne peut donc pas recevoir d'invitation.")
    end
  end

  def validate_phone_number_present_for_motif_by_phone
    if motif.phone? && user.phone_number.blank?
      errors.add(:base, "Le motif est par téléphone mais  le numéro de #{user.full_name} n'est pas renseigné.")
    end
  end

  def user_cannot_be_relative
    if user.relative?
      errors.add(:base, "Les invitations ne sont pas encore possible pour les proches.")
    end
  end

  def motif_is_supported
    if motif.collectif?
      errors.add(:base, "Les invitations ne sont pas encore possible pour les motifs collectifs")
    end

    if motif.requires_ants_predemande_number?
      errors.add(:base, "Les invitations ne sont pas encore possible pour les motifs liés à France Titres")
    end
  end

  def set_token
    # On reprend la même logique que CustomDeviseTokenGenerator
    # En cas de collision de tokens (extrèmement improbable), Postgres lèvera une erreur parce qu'on a un index avec une contrainte d'unicité.
    self.token = SecureRandom.send(:choose, [*"A".."Z", *"0".."9"], 12)
  end
end
