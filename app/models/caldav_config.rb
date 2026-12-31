class CaldavConfig < ApplicationRecord
  has_paper_trail

  # Attributes
  encrypts :caldav_password, deterministic: true
  enum :remote_access_status, { ok: "ok", unauthorized: "unauthorized" }, scopes: false, instance_methods: false

  # Relations
  belongs_to :agent

  # Validations
  validates :caldav_calendar_color, css_hex_color: true, allow_blank: true

  # Passed to Http#timeout, see https://github.com/httprb/http/blob/v5.3.1/lib/http/chainable.rb#L85
  CALENDAV_CLIENT_HTTP_TIMEOUT = {
    connect: 2,
    read: 30,
    write: 30,
  }.freeze

  def caldav_client
    Calendav::Client.new(caldav_credentials, timeout: CALENDAV_CLIENT_HTTP_TIMEOUT)
  end

  def caldav_credentials
    Calendav::Credentials::Standard.new(
      host: caldav_agenda_url,
      username: caldav_username,
      password: caldav_password,
      authentication: :basic_auth
    )
  end

  def latest_successful_execution
    sync_executions.successful.order(:ended_at).last
  end

  def no_recent_successful_sync?
    latest_successful_execution && latest_successful_execution.ended_at < 6.hours.ago
  end

  def disconnect_in_progress?
    caldav_disconnect_started_at.present?
  end

  def unreachable?
    remote_access_status == "unauthorized"
  end

  def ready_to_sync?
    !unreachable? && !disconnect_in_progress?
  end

  # Réponse 401 : le serveur CalDAV n’accepte plus le mot de passe (changé ou révoqué, compte supprimé, etc.) : la config est cassée.
  # L’agent est prévenu par mail et les jobs d’import et d’export sont ignorés
  # jusqu’à ce qu’il enregistre des identifiants qui fonctionnent.
  def flag_as_unauthorized!
    rejected_password = caldav_password

    # Plusieurs jobs peuvent échouer en même temps : le verrou garantit qu’on n’envoie qu’un seul mail.
    # Il recharge aussi la config, que l’agent a pu modifier pendant l’exécution du job.
    with_lock do
      next if remote_access_status == "unauthorized" || disconnect_in_progress?
      next if caldav_password != rejected_password

      update!(remote_access_status: "unauthorized")

      # Pour que l’import lancé à la réparation ne soit pas ignoré si une synchro a réussi il y a moins d’une minute
      Caldav::ImportAbsencesFromCaldavJob.clear_latest_run_timestamp(agent_id:)

      Agents::CaldavSyncMailer.with(agent:).password_rejected.deliver_later
    end
  end

  private

  def sync_executions
    ExternalCalendarSyncExecution.where(agent_id:, calendar_url: caldav_agenda_url)
  end
end
