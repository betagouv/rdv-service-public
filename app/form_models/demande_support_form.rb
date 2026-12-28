class DemandeSupportForm
  include ActiveModel::Model

  ATTRIBUTES = %i[current_domain role sujet first_name last_name phone_number email message user_id agent_id].freeze
  attr_accessor(*ATTRIBUTES)

  validates(*ATTRIBUTES.excluding(:phone_number, :user_id, :agent_id), presence: true)
  validates :message, length: { maximum: 3_000 * 3 } # 3 000 caractères ~= 1 page A4
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }

  def initialize(current_domain:, role: nil, sujet: nil, first_name: nil, last_name: nil, phone_number: nil, email: nil, message: nil, user_id: nil, agent_id: nil)
    @current_domain = current_domain
    role = role.presence&.to_sym
    @role = role.in?(%i[usager agent]) ? role : nil
    @sujet = sujet
    @first_name = first_name
    @last_name = last_name
    @phone_number = phone_number
    @email = email
    @message = message
    @user_id = user_id
    @agent_id = agent_id
  end

  def role_usager? = role == :usager
  def role_agent? = role == :agent

  def submit
    return false unless valid?

    create_zammad_ticket
    true
  rescue Faraday::Error => e
    Sentry.capture_exception(e)
    errors.add(:base, "Votre demande n’a pas pu être envoyée à cause d’un problème technique. Veuillez réessayer dans quelques instants.")
    false
  end

  private

  def create_zammad_ticket
    zammad_customer = ZammadCustomer.new(email:, rdvsp_role: role, phone: phone_number, firstname: first_name, lastname: last_name)
    augmenter = ZammadCustomer::Augmenter.new(zammad_customer)

    if user_id.present?
      augmenter.augment_with_user(User.find(user_id))
    elsif agent_id.present?
      augmenter.augment_with_agent(Agent.find(agent_id))
    else
      augmenter.run
    end

    created_zammad_customer = ZammadApiClient.upsert_customer(zammad_customer)
    ZammadApiClient.create_ticket(
      customer_id: created_zammad_customer["id"],
      sender_role: role,
      subject: sujet,
      body: ticket_body,
      tags: [current_domain.to_s, "Formulaire Demande Support"]
    )
  end

  # Nous utilisons cette méthode uniquement pour Zammad car Crisp permet de stocker les informations de contact
  # dans les métadonnées de la conversation
  def ticket_body
    <<~BODY
      #{message}

      ---
      Prénom : #{first_name}
      Nom: #{last_name}
      Email: #{email}
      Téléphone: #{phone_number || 'N/A'}

      Message envoyé depuis le formulaire de contact le #{I18n.l(Time.zone.now, format: :long)}
    BODY
  end
end
