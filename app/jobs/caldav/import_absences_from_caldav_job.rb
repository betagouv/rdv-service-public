module Caldav
  class ImportAbsencesFromCaldavJob < Caldav::BaseJob
    include GoodJob::ActiveJobExtensions::Concurrency

    good_job_concurrency_rule(
      label: -> { "Caldav::ImportAbsencesFromCaldavJob-#{arguments.first}" },
      apply_label: true,
      total_limit: 1
    )

    before_enqueue { |job| throw :abort unless CaldavConfig.find_by(agent_id: job.arguments.first)&.ready_to_sync? }
    before_perform { |job| throw :abort unless CaldavConfig.find_by(agent_id: job.arguments.first)&.ready_to_sync? }
    before_enqueue { |job| throw :abort if job.class.synced_during_last_minute?(agent_id: job.arguments.first) }
    before_perform { |job| throw :abort if job.class.synced_during_last_minute?(agent_id: job.arguments.first) }

    def self.store_latest_run_timestamp(agent_id:)
      Redis.with_connection { _1.set("latest_caldav_import:#{agent_id}", Time.zone.now, ex: 1.minute) }
    end

    def self.clear_latest_run_timestamp(agent_id:)
      Redis.with_connection { _1.del("latest_caldav_import:#{agent_id}") }
    end

    def self.synced_during_last_minute?(agent_id:)
      Redis.with_connection { _1.get("latest_caldav_import:#{agent_id}") }&.to_time&.after?(1.minute.ago)
    end

    # Pour comprendre l'usage de la gem Calendav, voir la doc très claire :
    # https://github.com/pat/calendav?tab=readme-ov-file#synchronising
    #
    def perform(agent_id)
      @agent = Agent.find(agent_id)
      Sentry.set_user({ id: @agent.id, role: "Agent", email: @agent.email })

      sync_logger.start!

      fetch_events_service = Caldav::FetchEvents.new(@agent, sync_logger)
      fetch_events_service.fetch_changes

      if fetch_events_service.duplicate_urls?
        disable_sync_because_of_incompatible_server and return
      end

      update_local_events!(fetch_events_service)

      sync_logger.finalize!(successful: true)
      self.class.store_latest_run_timestamp(agent_id:)
      AgendaChannel.broadcast_to(agent_id, model: "ExternalCalendarEvent") if fetch_events_service.any_changes?
    rescue Caldav::FetchEvents::SyncReportServerError => e
      sync_logger.log("Error: #{e.message}. Sync token supprimé, relance d’une synchro complète.")
      sync_logger.finalize!(successful: false)

      caldav_config.update!(caldav_sync_token: nil)
      # retry_job et non perform_later : la limite de concurrence rejetterait un nouveau job tant que celui-ci tourne
      retry_job
    rescue StandardError => e
      sync_logger.log("Error: #{e.message}")
      sync_logger.finalize!(successful: false)

      if e.is_a?(Calendav::RequestError) && e.response.status.code == 401
        caldav_config.flag_as_unauthorized!
        raise UnauthorizedError, e.message
      else
        raise
      end
    end

    private

    # Plusieurs événements distincts partagent la même url : ce serveur est incompatible avec notre modèle.
    # On supprime la synchro (comme le fait l'agent depuis les paramètres) et on le prévient.
    def disable_sync_because_of_incompatible_server
      sync_logger.log("Error: plusieurs événements ont la même URL, serveur incompatible. Synchro supprimée.")
      sync_logger.finalize!(successful: false)

      Caldav::MassDestroyEventsAndAbsencesJob.perform_later(@agent)
      Agents::CaldavSyncMailer.with(agent: @agent).sync_disabled_incompatible_server.deliver_later
      Sentry.capture_message("Serveur CalDAV incompatible : URLs en doublon", extra: { agent_id: @agent.id })
    end

    def update_local_events!(fetch_events_service)
      updated_events = fetch_events_service.updated_events
      # On exclut le traitement des événements provenant d'un RDV de chez nous
      urls_of_rdvs = AgentsRdv.where(caldav_url: updated_events.map(&:url)).pluck(:caldav_url).to_set
      updated_events = updated_events.reject { _1.url.in?(urls_of_rdvs) }

      hashes_to_upsert = updated_events.map { _1.to_external_calendar_event_hash(@agent.id) }

      deleted_event_urls = fetch_events_service.deleted_event_urls

      ExternalCalendarEvent.transaction do
        ExternalCalendarEvent.upsert_all(hashes_to_upsert, unique_by: :index_external_calendar_events_on_agent_id_and_url) # rubocop:disable Rails/SkipsModelValidations

        ExternalCalendarEvent.where(agent: @agent, url: deleted_event_urls).delete_all if deleted_event_urls.any?

        caldav_config.update!(caldav_sync_token: fetch_events_service.new_sync_token, caldav_ctag: fetch_events_service.new_ctag)

        sync_logger.log("New/updated: #{updated_events.size}, deleted : #{deleted_event_urls.size}")
      end
    end

    def caldav_config
      @agent.caldav_config
    end

    def sync_logger
      @sync_logger ||= ExternalCalendarSyncExecution.new(agent_id: @agent.id, calendar_url: caldav_config.caldav_agenda_url)
    end
  end
end
