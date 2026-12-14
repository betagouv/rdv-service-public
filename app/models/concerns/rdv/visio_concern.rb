module Rdv::VisioConcern
  extend ActiveSupport::Concern

  VALID_DOMAINS = %w[
    webinaire.numerique.gouv.fr
    webconf.numerique.gouv.fr
    visio.numerique.gouv.fr
    visio-sandbox.beta.numerique.gouv.fr
    visio-agents.education.fr
    teams.live.com
    meet.google.com
    zoom.us
    meet.jit.si
    kmeet.infomaniak.com
    webex.com
  ].freeze

  VISIO_URL_TYPES = %w[default custom].freeze

  included do
    validates :visio_url_type, inclusion: { in: VISIO_URL_TYPES }
    validates :visio_url_custom, presence: true, if: -> { visio_url_type == "custom" }
    validate :validate_visio_url_custom, if: -> { visio_url_custom.present? }

    # Le jeton Menshen ne dépend pas de la session : le salon peut être créé quel que soit l'auteur du RDV (usager, autre agent, API…)
    after_create_commit :enqueue_visio_room_creation, if: :visio_room_creation_needed?
  end

  def visio_room_creation_needed?
    motif.visio? && visio_url_custom.blank? && not_cancelled? && !ENV["VISIO_NUMERIQUE_DISABLED"] &&
      agents.with_valid_menshen_access_token.exists?
  end

  # Webconf a fermé : sans URL custom (générée via Visio ou fournie par l'agent), il n'y a pas encore de lien
  # Il faudra certainement refacto cette méthode à terme
  def visio_url
    visio_url_custom.presence if motif.visio?
  end

  # On préfère renvoyer un lien stable vers le RDV (qui redirige vers visio_url) plutôt que le lien
  # de visio en direct. Cela permet de gérer les changements de fournisseurs de visio,
  # et de ne pas casser les liens envoyés par email.
  # Le lien contient un token qui ne donne accès qu'à la visio : il fonctionne même si la notification est transférée.
  def visio_join_url
    Rails.application.routes.url_helpers.visio_from_token_url(signed_id(purpose: :visio), host: domain.host_name)
  end

  def enqueue_visio_room_creation
    Rdvs::CreateVisioRoomJob.perform_later(rdv_id: id)
  end

  def validate_visio_url_custom
    res = URI::DEFAULT_PARSER.make_regexp(%w[http https]).match(visio_url_custom)
    if !res
      errors.add :visio_url_custom, "n’est pas une URL valide"
    elsif VALID_DOMAINS.none? { |domain| res[4].end_with?(domain) }
      errors.add :visio_url_custom, "doit provenir d’un des domaines suivants : #{VALID_DOMAINS.to_sentence}"
    end
  end

  # visio_url_type est un attribut PORO non persisté qui permet d’afficher les radio buttons
  # on pourra le déplacer vers les objets RdvForm lorsque ceux-ci seront correctement utilisés 😅
  def visio_url_type
    if @visio_url_type
      @visio_url_type
    elsif visio_url_custom.present?
      "custom"
    else
      "default"
    end
  end

  # ce setter permet de vider l’URL custom lors de l’édition d’un RDV existant
  def visio_url_type=(new_val)
    @visio_url_type = new_val
    self.visio_url_custom = nil if new_val == "default"
  end
end
