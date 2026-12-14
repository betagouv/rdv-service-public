class RdvPlan < ApplicationRecord
  self.ignored_columns += ["location_type"]

  has_paper_trail(
    only: %i[planning_agent_id rdv_id user_id rdv_agent_id motif_id lieu_id starts_at duration_in_minutes return_url dossier_url]
  )

  belongs_to :planning_agent, class_name: "Agent"
  belongs_to :user

  belongs_to :rdv_agent, class_name: "Agent", optional: true
  belongs_to :motif, optional: true
  belongs_to :lieu, optional: true
  belongs_to :rdv, optional: true
  belongs_to :rdv_invitation, optional: true

  # Le `optional: true` sur les oauth_application est un peu anticipé : on pourra avoir ce cas quand des
  # rdv_plans seront créés en natif depuis l'application, probablement pour enregistrer un brouillon de rdv
  # TODO: il faudrait mettre à jour la spec swagger pour utiliser de l'oauth pour pouvoir enlever le `optional: true`
  belongs_to :oauth_application, class_name: "Doorkeeper::Application", optional: true

  delegate :organisation, to: :motif

  validate :return_url_is_authorized

  def update_user_and_add_to_organisation!(user_attributes)
    user.update!(user_attributes)

    UserProfile.find_or_initialize_by(user_id: user.id, organisation_id: motif.organisation_id).save!
  end

  def preference
    planning_agent.rdv_plan_preferences.find { _1.oauth_application_id == oauth_application_id }
  end

  def build_base_invitation
    RdvInvitation.new(motif:, lieu:, user:, inviting_agent: planning_agent)
  end

  def invitation_next_available_date
    build_base_invitation.next_available_date
  end

  def build_invitation(attributes, pro_connect_access_token:)
    build_base_invitation.tap do |rdv_invitation|
      rdv_invitation.assign_attributes(attributes)
      rdv_invitation.visio_url_custom = visio_url_custom(pro_connect_access_token)
    end
  end

  def create_rdv_and_notify(participation_attributes:, pro_connect_access_token: nil)
    rdv = Rdv.create(
      motif:, lieu:, starts_at:,
      agents: [rdv_agent],
      participations: [Participation.new(participation_attributes.merge(user_id: user.id))],
      organisation: organisation,
      created_by: planning_agent,
      ends_at: starts_at + (duration_in_minutes || motif.default_duration_in_min).minutes,
      visio_url_custom: visio_url_custom(pro_connect_access_token)
    )

    if rdv.persisted?
      update(rdv:)
      Notifiers::RdvCreated.perform_with(rdv, planning_agent)
    end

    rdv
  end

  private

  def visio_url_custom(pro_connect_access_token)
    return unless motif&.visio?
    return if ENV["VISIO_NUMERIQUE_DISABLED"]

    VisioNumerique::CreateRoom.new(agent: planning_agent, pro_connect_access_token:).visio_url
  end

  def return_url_is_authorized
    return if return_url.blank?

    return_uri = URI.parse(return_url)

    unless return_uri.scheme&.in?(%w[http https])
      errors.add(:return_url, "Doit utiliser http ou https")
    end

    authorized_domain_names = oauth_application.redirect_uri.split("\n").map do |uri|
      URI.parse(uri).host
    end
    unless return_uri.host&.in?(authorized_domain_names)
      errors.add(:return_url, "n'est pas un nom de domaine autorisé")
    end
  end
end
