# Toutes les spécificités des différents domaines doivent apparaître dans ce fichier

Domain = Struct.new(
  :id,
  :name,
  :logo_path,
  :public_logo_path,
  :public_dark_logo_path,
  :dark_logo_path,
  :presentation_for_agents_template_name,
  :address_selection_template_name,
  :search_banner_template_name,
  :sms_sender_name,
  :online_reservation_with_public_link,
  :support_email,
  :secretariat_email,
  :verticale,
  :allow_self_onboarding,
  keyword_init: true
)

class Domain
  ALL = [
    RDV_SOLIDARITES = new(
      id: "RDV_SOLIDARITES",
      logo_path: "logos/logo_solidarites.svg",
      public_logo_path: "/logo_solidarites.png",
      public_dark_logo_path: "/logo_solidarites_dark.png",
      dark_logo_path: "logos/logo_sombre_solidarites.svg",
      name: "RDV Solidarités",
      presentation_for_agents_template_name: "rdv_solidarites_presentation_for_agents",
      address_selection_template_name: "search/address_selection/rdv_solidarites",
      search_banner_template_name: "search/banners/rdv_solidarites",
      online_reservation_with_public_link: false,
      sms_sender_name: "RdvSoli",
      support_email: "support@rdv-solidarites.fr",
      verticale: :rdv_solidarites,
      allow_self_onboarding: false,
      secretariat_email: "secretariat-auto@rdv-solidarites.fr"
      # secretariat_email est utilisé comme adresse de "Reply-To" pour les e-mails
      # qui contiennent des ICS. Lorsque l'événement ICS est acceptée par le
      # client mail / calendrier, ce client mail envoie un accusé de réception
      # à cette adresse (ex: "Accepted: RDV Consultation médicale ").
    ),

    RDV_AIDE_NUMERIQUE = new(
      id: "RDV_AIDE_NUMERIQUE",
      logo_path: "logos/logo_aide_numerique.svg",
      public_logo_path: "/logo_aide_numerique.png",
      public_dark_logo_path: "/logo_aide_numerique_dark.png",
      dark_logo_path: "logos/logo_sombre_aide_numerique.svg",
      name: "RDV Aide Numérique",
      presentation_for_agents_template_name: "presentation_for_cnfs",
      address_selection_template_name: "search/address_selection/rdv_aide_numerique",
      search_banner_template_name: "search/banners/rdv_aide_numerique",
      online_reservation_with_public_link: true,
      sms_sender_name: "RdvAideNum",
      support_email: "support@rdv-service-public.fr",
      verticale: :rdv_aide_numerique,
      allow_self_onboarding: false,
      secretariat_email: "secretariat-auto@rdv-solidarites.fr"
    ),

    RDV_SERVICE_PUBLIC = new(
      id: "RDV_SERVICE_PUBLIC",
      logo_path: "logos/logo_rdv_service_public.svg",
      public_logo_path: "/logo_rdv_service_public.png",
      public_dark_logo_path: "/logo_rdv_service_public_dark.png",
      dark_logo_path: "logos/logo_sombre_rdv_service_public.svg",
      name: "RDV Service Public",
      presentation_for_agents_template_name: "nouvel_espace_rdv_service_public",
      address_selection_template_name: nil,
      search_banner_template_name: "search/banners/rdv_service_public",
      online_reservation_with_public_link: true,
      sms_sender_name: "RDV S.P.",
      support_email: "support@rdv-service-public.fr",
      verticale: :rdv_mairie,
      allow_self_onboarding: true,
      secretariat_email: "secretariat-auto@rdv-service-public.fr"
    ),

    RDV_SERVICE_PUBLIC_ETAT = new(
      id: "RDV_SERVICE_PUBLIC_ETAT",
      logo_path: "logos/logo_rdv_service_public.svg",
      public_logo_path: "/logo_rdv_service_public.png",
      public_dark_logo_path: "/logo_rdv_service_public_dark.png",
      dark_logo_path: "logos/logo_sombre_rdv_service_public.svg",
      name: "RDV Service Public",
      presentation_for_agents_template_name: "nouvel_espace_rdv_service_public",
      address_selection_template_name: nil,
      search_banner_template_name: "search/banners/rdv_service_public",
      online_reservation_with_public_link: true,
      sms_sender_name: "RDV S.P.",
      support_email: "support@rdv-service-public.fr",
      verticale: :rdv_etat,
      allow_self_onboarding: true,
      secretariat_email: "secretariat-auto@rdv-service-public.fr"
    ),
  ].freeze

  # Dans le cadre de l’instance RDV Service Public, nous ne proposons pas de sélection d’adresse à l’usager, et nous avons des adresses de lieux
  # à l’étranger qui ne peuvent pas être géocodées par la BAN.
  # On souhaite donc proposer aux agents de pouvoir ajouter des lieux en bypassant le géocodage.
  def accept_lieu_address_without_geocoding?
    !provides_address_selection?
  end

  def provides_address_selection?
    address_selection_template_name.present?
  end

  def documentation_url
    "https://aide.rdv-service-public.fr"
  end

  def pro_connect_client_id
    {
      RDV_SOLIDARITES => ENV["PRO_CONNECT_RDVS_CLIENT_ID"],
      RDV_AIDE_NUMERIQUE => ENV["PRO_CONNECT_RDVAN_CLIENT_ID"],
      RDV_SERVICE_PUBLIC => ENV["PRO_CONNECT_RDVSP_CLIENT_ID"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["PRO_CONNECT_RDVSP_ETAT_CLIENT_ID"],
    }.fetch(self)
  end

  def pro_connect_client_secret
    {
      RDV_SOLIDARITES => ENV["PRO_CONNECT_RDVS_CLIENT_SECRET"],
      RDV_AIDE_NUMERIQUE => ENV["PRO_CONNECT_RDVAN_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC => ENV["PRO_CONNECT_RDVSP_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["PRO_CONNECT_RDVSP_ETAT_CLIENT_SECRET"],
    }.fetch(self)
  end

  def menshen_client_id
    {
      RDV_SOLIDARITES => ENV["MENSHEN_RDVS_CLIENT_ID"],
      RDV_AIDE_NUMERIQUE => ENV["MENSHEN_RDVAN_CLIENT_ID"],
      RDV_SERVICE_PUBLIC => ENV["MENSHEN_RDVSP_CLIENT_ID"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["MENSHEN_RDVSP_ETAT_CLIENT_ID"],
    }.fetch(self)
  end

  def menshen_client_secret
    {
      RDV_SOLIDARITES => ENV["MENSHEN_RDVS_CLIENT_SECRET"],
      RDV_AIDE_NUMERIQUE => ENV["MENSHEN_RDVAN_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC => ENV["MENSHEN_RDVSP_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["MENSHEN_RDVSP_ETAT_CLIENT_SECRET"],
    }.fetch(self)
  end

  def france_connect_v2_client_id
    {
      RDV_SOLIDARITES => ENV["FRANCECONNECT_V2_RDVS_CLIENT_ID"],
      RDV_AIDE_NUMERIQUE => ENV["FRANCECONNECT_V2_RDVAN_CLIENT_ID"],
      RDV_SERVICE_PUBLIC => ENV["FRANCECONNECT_V2_RDVSP_CLIENT_ID"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["FRANCECONNECT_V2_RDVSP_ETAT_CLIENT_ID"],
    }.fetch(self)
  end

  def france_connect_v2_client_secret
    {
      RDV_SOLIDARITES => ENV["FRANCECONNECT_V2_RDVS_CLIENT_SECRET"],
      RDV_AIDE_NUMERIQUE => ENV["FRANCECONNECT_V2_RDVAN_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC => ENV["FRANCECONNECT_V2_RDVSP_CLIENT_SECRET"],
      RDV_SERVICE_PUBLIC_ETAT => ENV["FRANCECONNECT_V2_RDVSP_ETAT_CLIENT_SECRET"],
    }.fetch(self)
  end

  def host_name
    case Rails.env.to_sym
    when :production
      if ENV["IS_REVIEW_APP"] == "true"
        # Les review apps utilisent un domaine de Scalingo, elles
        # ne permettent donc pas d'utiliser plusieurs domaines.
        URI.parse(ENV.fetch("HOST", nil)).host
      elsif ENV["RDV_SOLIDARITES_INSTANCE_NAME"] == "STAGING"
        {
          RDV_SOLIDARITES => "staging.rdv-solidarites.fr", # sous-domaine pas configuré
          RDV_AIDE_NUMERIQUE => "staging.rdv-aide-numerique.fr", # sous-domaine pas configuré
          RDV_SERVICE_PUBLIC => "staging.rdv-service-public.fr",
          RDV_SERVICE_PUBLIC_ETAT => "staging.rdv.numerique.gouv.fr",
        }.fetch(self)
      elsif ENV["RDV_SOLIDARITES_INSTANCE_NAME"] == "DEMO"
        {
          RDV_SOLIDARITES => "demo.rdv-solidarites.fr",
          RDV_AIDE_NUMERIQUE => "demo.rdv-aide-numerique.fr",
          RDV_SERVICE_PUBLIC => "demo.rdv.anct.gouv.fr",
          RDV_SERVICE_PUBLIC_ETAT => "demo.rdv.numerique.gouv.fr",
        }.fetch(self)
      else
        {
          RDV_SOLIDARITES => "www.rdv-solidarites.fr",
          RDV_AIDE_NUMERIQUE => "www.rdv-aide-numerique.fr",
          RDV_SERVICE_PUBLIC => "rdv.anct.gouv.fr",
          RDV_SERVICE_PUBLIC_ETAT => "rdv.numerique.gouv.fr",
        }.fetch(self)
      end
    when :development
      {
        RDV_SOLIDARITES => "www.rdv-solidarites.localhost",
        RDV_AIDE_NUMERIQUE => "www.rdv-aide-numerique.localhost",
        RDV_SERVICE_PUBLIC => "www.rdv-mairie.localhost",
        RDV_SERVICE_PUBLIC_ETAT => "www.rdv-etat.localhost",
      }.fetch(self)
    when :test
      {
        RDV_SOLIDARITES => "www.rdv-solidarites-test.localhost",
        RDV_AIDE_NUMERIQUE => "www.rdv-aide-numerique-test.localhost",
        RDV_SERVICE_PUBLIC => "www.rdv-service-public-test.localhost",
        RDV_SERVICE_PUBLIC_ETAT => "www.rdv-service-public-etat-test.localhost",
      }.fetch(self)
    else
      raise "Rails.env not recognized: #{Rails.env.inspect}"
    end
  end

  def reply_host_name
    case Rails.env.to_sym
    when :production
      if ENV["IS_REVIEW_APP"] == "true"
        nil
      elsif ENV["RDV_SOLIDARITES_INSTANCE_NAME"] == "STAGING"
        {
          RDV_SERVICE_PUBLIC => "reply.staging.rdv-service-public.fr",
          RDV_SERVICE_PUBLIC_ETAT => "reply.staging.rdv-service-public.fr",
          # c’est le seul staging réellement ouvert pour l’instant
        }.fetch(self, nil)
      elsif ENV["RDV_SOLIDARITES_INSTANCE_NAME"] == "DEMO"
        {
          RDV_SOLIDARITES => "reply.demo.rdv-solidarites.fr",
          RDV_AIDE_NUMERIQUE => "reply.demo.rdv-aide-numerique.fr",
          RDV_SERVICE_PUBLIC => "reply.demo.rdv-service-public.fr",
          RDV_SERVICE_PUBLIC_ETAT => "reply.demo.rdv-service-public.fr",
        }.fetch(self)
      else
        {
          RDV_SOLIDARITES => "reply.rdv-solidarites.fr",
          RDV_AIDE_NUMERIQUE => "reply.rdv-aide-numerique.fr",
          RDV_SERVICE_PUBLIC => "reply.rdv-service-public.fr", # TODO: remplacer par anct.gouv.fr une fois les DNS déployés
          RDV_SERVICE_PUBLIC_ETAT => "reply.rdv-service-public.fr",
        }.fetch(self)
      end
    when :development
      {
        RDV_SOLIDARITES => "reply.rdv-solidarites.localhost",
        RDV_AIDE_NUMERIQUE => "reply.rdv-aide-numerique.localhost",
        RDV_SERVICE_PUBLIC => "reply.rdv-mairie.localhost",
        RDV_SERVICE_PUBLIC_ETAT => "reply.rdv-etat.localhost",
      }.fetch(self)
    when :test
      {
        RDV_SOLIDARITES => "reply.rdv-solidarites-test.localhost",
        RDV_AIDE_NUMERIQUE => "reply.rdv-aide-numerique-test.localhost",
        RDV_SERVICE_PUBLIC => "reply.rdv-service-public-test.localhost",
        RDV_SERVICE_PUBLIC_ETAT => "reply.rdv-service-public.localhost",
      }.fetch(self)
    else
      raise "Rails.env not recognized: #{Rails.env.inspect}"
    end
  end

  def default?
    self == RDV_SERVICE_PUBLIC
  end
  alias default default?

  ALL_BY_HOST_NAME = ALL.index_by(&:host_name)

  def self.find_matching(domain_name)
    return review_app_domain if ENV["IS_REVIEW_APP"] == "true"

    ALL_BY_HOST_NAME.fetch(domain_name) { RDV_SERVICE_PUBLIC }
  end

  # Les review apps utilisent un host de Scalingo, elles ne permettent
  # donc pas de tester la correspondance du domaine via le host.
  def self.review_app_domain
    if ENV["REVIEW_APP_DOMAIN"].present?
      find(ENV["REVIEW_APP_DOMAIN"])
    else
      RDV_SOLIDARITES
    end
  end

  def self.default_domain_for_current_instance
    if ENV["DEFAULT_DOMAIN_IS_RDV_SOLIDARITES"] == "true"
      RDV_SOLIDARITES
    else
      RDV_SERVICE_PUBLIC
    end
  end

  def self.find(id)
    ALL.find { _1.id == id } or raise "Can't find domain with id=#{id}"
  end

  def to_s
    name
  end

  def rdv_service_public?
    in?([RDV_SERVICE_PUBLIC, RDV_SERVICE_PUBLIC_ETAT])
  end
end
