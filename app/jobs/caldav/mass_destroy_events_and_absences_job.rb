module Caldav
  class MassDestroyEventsAndAbsencesJob < Caldav::BaseJob
    queue_as :latency_5m
    include ExtendedRetryStrategyConcern

    before_enqueue do |job|
      job.arguments.first.caldav_config&.update!(caldav_disconnect_started_at: Time.zone.now)
    end

    def perform(agent)
      @agent = agent
      Sentry.set_user({ id: @agent.id, role: "Agent", email: @agent.email })

      return unless @agent.caldav_config&.disconnect_in_progress?

      cleanup_exported_rdvs
      delete_imported_events

      @agent.caldav_config.destroy!
    end

    private

    def cleanup_exported_rdvs
      @agent.agents_rdvs.where.not(caldav_url: nil).each do |agents_rdv|
        begin
          caldav_client.events.delete(agents_rdv.caldav_url)
        rescue Calendav::RequestError => e
          # On ignore les erreurs 404 (event déjà supprimé côté Caldav)
          raise unless e.response.status == 404
        end

        # On utilise #update_columns pour éviter de lancer les callbacks, dont notamment celui qui amène à l'exécution de ce job
        agents_rdv.update_columns(caldav_url: nil) # rubocop:disable Rails/SkipsModelValidations
      end
    rescue Calendav::RequestError => e
      if e.response.status.in?([401, 403])
        # Ces erreurs sont fatales, on renonce à nettoyer les events distants, et on supprime leur référence locale.
        @agent.agents_rdvs.where.not(caldav_url: nil).update_all(caldav_url: nil) # rubocop:disable Rails/SkipsModelValidations
      else
        raise
      end
    end

    def delete_imported_events
      ExternalCalendarEvent.where(agent: @agent).delete_all
      AgendaChannel.broadcast_to(@agent.id, model: "ExternalCalendarEvent")
    end

    def caldav_client
      @caldav_client ||= @agent.caldav_config.caldav_client
    end
  end
end
