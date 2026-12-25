class CaldavConfig < ApplicationRecord
  has_paper_trail

  encrypts :caldav_password, deterministic: true

  belongs_to :agent

  validates :caldav_calendar_color, css_hex_color: true, allow_blank: true

  # Quand une config est cassée, on n'enqueue plus de synchro tant que l'agent n'a pas agi :
  # - unauthorized (401) : réparable en saisissant un nouveau mot de passe
  # - forbidden (403) : pas de droits sur le calendrier, il faut supprimer la config puis en recréer une
  enum :broken_reason, { unauthorized: "unauthorized", forbidden: "forbidden" }, prefix: :broken

  scope :broken, -> { where.not(broken_reason: nil) }

  BROKEN_REASONS_BY_HTTP_STATUS = { 401 => :unauthorized, 403 => :forbidden }.freeze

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

  # Retourne nil si l'erreur ne signifie pas que la config est cassée
  def self.broken_reason_for(error)
    BROKEN_REASONS_BY_HTTP_STATUS[error.response.status.code] if error.is_a?(Calendav::RequestError)
  end

  def broken?
    broken_reason.present?
  end

  def flag_as_broken!(reason)
    # Plusieurs jobs peuvent échouer en même temps : le verrou garantit qu'on n'envoie qu'un seul mail.
    with_lock do
      next if broken_forbidden? || broken_reason == reason.to_s

      update!(broken_reason: reason)
      Agents::CaldavSyncMailer.with(agent:, broken_reason: reason.to_s).config_broken.deliver_later
    end
  end

  def latest_successful_execution
    sync_executions.successful.order(:ended_at).last
  end

  def disconnect_in_progress?
    caldav_disconnect_started_at.present?
  end

  private

  def sync_executions
    ExternalCalendarSyncExecution.where(agent_id:, calendar_url: caldav_agenda_url)
  end
end
