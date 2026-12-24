module Caldav
  class MassDestroyEventsAndAbsencesJob < Caldav::BaseJob
    queue_as :latency_5m
    include ExtendedRetryStrategyConcern

    before_enqueue do |job|
      job.arguments.first.caldav_config&.update!(caldav_disconnect_started_at: Time.zone.now)
    end

    def perform(agent)
      Sentry.set_user({ id: agent.id, role: "Agent", email: agent.email })

      return unless agent.caldav_config&.disconnect_in_progress?

      mass_destroy_events(agent)

      ExternalCalendarEvent.where(agent:).delete_all
      AgendaChannel.broadcast_to(agent.id, model: "ExternalCalendarEvent")

      agent.caldav_config.destroy!
    end

    private

    def mass_destroy_events(agent)
      local_caldav_event_urls(agent).each do |agents_rdv|
        begin
          agent.caldav_config.caldav_client.events.delete(agents_rdv.caldav_url)
        rescue Calendav::RequestError => e
          case e.response.status
          when 404
            # On ignore les erreurs 404 (event déjà supprimé côté Caldav)
          when 401, 403
            local_caldav_event_urls(agent).update_all(caldav_url: nil) # rubocop:disable Rails/SkipsModelValidations
            return # rubocop:disable Lint/NonLocalExitFromIterator
          else
            raise e
          end
        end

        # On utilise #update_columns pour éviter de lancer les callbacks, dont notamment celui qui amène à l'exécution de ce job
        agents_rdv.update_columns(caldav_url: nil) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    def local_caldav_event_urls(agent)
      agent.agents_rdvs.where.not(caldav_url: nil)
    end
  end
end
