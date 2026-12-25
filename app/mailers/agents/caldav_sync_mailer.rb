class Agents::CaldavSyncMailer < ApplicationMailer
  default to: -> { @agent.email }

  def sync_disabled_incompatible_server
    @agent = params[:agent]
    mail(subject: "Votre synchronisation CalDAV a été supprimée")
  end

  def config_broken
    @agent = params[:agent]
    @remote_access_status = params[:remote_access_status]
    mail(subject: "Votre synchronisation CalDAV est interrompue")
  end

  private

  def domain
    @agent.domain
  end
end
