class Agents::CaldavSyncController < AgentAuthController
  layout "application_agent_config"
  before_action { @active_agent_preferences_menu_item = :synchronisation }
  before_action :set_editable_caldav_config, only: %i[edit update_display update_password]

  def show
    skip_authorization
  end

  def calendar_selection
    skip_authorization
    client = Calendav::Client.new(
      Calendav::Credentials::Standard.new(
        host: params[:caldav_agenda_url],
        username: params[:caldav_username],
        password: params[:caldav_password],
        authentication: :basic_auth
      )
    )

    begin
      # CalDAV peut retourner des calendriers (VEVENT) et des listes de tâches (VTODO), on ne veut que les calendriers.
      calendars = client.calendars.list.select { |c| c.components.include?("VEVENT") }
      preselected_url = params[:caldav_agenda_url].to_s.chomp("/")
    rescue Calendav::RequestError => e
      Sentry.capture_exception(e, level: "debug")
      flash[:alert] = if CaldavConfig.access_denied?(e)
                        "L'authentification a échoué : #{e.message}. Veuillez vérifier votre identifiant et votre mot de passe."
                      elsif e.response.status == 404
                        "L'authentification a échoué : #{e.message}. Veuillez vérifier l'URL du serveur ou de l'agenda CalDAV."
                      else
                        "L'authentification a échoué : #{e.message}. Si l'erreur persiste veuillez contacter le support."
                      end
      redirect_to agents_calendar_sync_caldav_sync_path
    rescue StandardError => e
      Sentry.capture_exception(e, level: "debug")
      flash[:alert] = "Une erreur inattendue a été rencontrée, l'équipe de développement a été prévenue. Si l'erreur persiste veuillez contacter le support."
      redirect_to agents_calendar_sync_caldav_sync_path
    else
      render locals: { calendars: calendars, preselected_url: preselected_url }
    end
  end

  def update
    skip_authorization
    caldav_config.assign_attributes(permitted_params)

    error, = caldav_config_error
    if error.nil?
      flash[:success] = "La synchronisation avec votre agenda CalDAV #{caldav_config.caldav_username} est activée."
      save_and_start_sync!
    else
      flash[:alert] = error
    end

    redirect_to agents_calendar_sync_caldav_sync_path
  end

  def edit
    skip_authorization
  end

  # Le nom et la couleur ne sont utilisés que pour l’affichage dans le planning : pas besoin de revérifier la connexion ni de relancer de synchro.
  def update_display
    skip_authorization

    @caldav_config.update!(display_params)
    flash[:success] = "Les paramètres d’affichage de votre agenda CalDAV ont été mis à jour."
    redirect_to agents_calendar_sync_caldav_sync_path
  end

  # Réparation d’une config dont le mot de passe n’est plus accepté : on vérifie tout de suite que le nouveau fonctionne.
  def update_password
    skip_authorization
    return redirect_to agents_calendar_sync_caldav_sync_path unless @caldav_config.repairable_with_new_password?

    @caldav_config.caldav_password = params.expect(:caldav_password)
    error, access_forbidden = caldav_config_error

    if error.nil?
      flash[:success] = "Votre mot de passe a été mis à jour, la synchronisation de votre agenda CalDAV a repris."
      save_and_start_sync!
    else
      flash[:alert] = error
      if access_forbidden
        # Le mot de passe est accepté, mais pas l’accès au calendrier : la config n’est plus réparable.
        @caldav_config.save!
        @caldav_config.flag_as_broken!(:forbidden)
      end
    end

    redirect_to agents_calendar_sync_caldav_sync_path
  end

  def destroy
    skip_authorization
    Caldav::MassDestroyEventsAndAbsencesJob.perform_later(current_agent)
    redirect_to agents_calendar_sync_caldav_sync_path
  end

  private

  def save_and_start_sync!
    caldav_config.remote_access_status = "ok"
    caldav_config.save!
    Caldav::ImportAbsencesFromCaldavJob.perform_later(current_agent.id)
    # Rattrape aussi les RDV créés ou modifiés pendant que la synchro était interrompue
    Caldav::MassExportEventToCaldavJob.perform_later(current_agent)
  end

  def permitted_params
    params.permit(:caldav_agenda_url, :caldav_username, :caldav_password, :caldav_include_sensitive_data, :caldav_calendar_name, :caldav_calendar_color)
  end

  def display_params
    params.expect(caldav_config: %i[caldav_calendar_name caldav_calendar_color])
  end

  def set_editable_caldav_config
    @caldav_config = current_agent.caldav_config
    redirect_to agents_calendar_sync_caldav_sync_path if @caldav_config.nil? || @caldav_config.disconnect_in_progress?
  end

  # Vérifie la configuration CalDAV en 3 étapes : authentification, lecture, écriture.
  # Retourne nil si tout est OK, sinon le message d’erreur décrivant l’étape qui a échoué,
  # accompagné d’un booléen qui indique si l’accès au calendrier est interdit.
  def caldav_config_error
    client = caldav_config.caldav_client
    agenda_url = caldav_config.caldav_agenda_url

    begin
      client.principal_url
    rescue StandardError => e
      Sentry.capture_exception(e, level: "debug")
      return "L’authentification a échoué. Veuillez vérifier votre identifiant et votre mot de passe.", false
    end

    begin
      calendar = client.calendars.find(agenda_url, sync: true)
    rescue StandardError => e
      Sentry.capture_exception(e, level: "debug")
      return "L’accès en lecture au calendrier a échoué. Veuillez vérifier l’URL de l’agenda.", CaldavConfig.access_forbidden?(e)
    end

    if calendar.sync_token.blank? && calendar.ctag.blank? # voir Caldav::FetchEvents#fetch_changes
      Sentry.capture_message("Debug : serveur CalDAV sans sync-token ni ctag", level: "debug")
      return "Votre serveur CalDAV ne supporte pas la synchronisation incrémentale (sync-token ou ctag), requise pour connecter " \
             "votre agenda à RDV Service Public. Veuillez contacter votre fournisseur d’agenda ou utiliser un autre serveur CalDAV.", false
    end

    begin
      event_uid = CaldavUtils.generate_test_event_uid
      test_event = client.events.create(agenda_url, "#{event_uid}.ics", CaldavUtils.generate_test_event(event_uid).to_ical)
      client.events.delete(test_event.url) # On nettoie l’événement de test qu’on vient de créer
    rescue StandardError => e
      Sentry.capture_exception(e, level: "debug")
      return "L’accès en écriture au calendrier a échoué. Veuillez vérifier vos droits d’accès à l’agenda.", CaldavConfig.access_forbidden?(e)
    end

    nil
  end

  def caldav_config
    @caldav_config ||= current_agent.caldav_config || current_agent.build_caldav_config
  end

  def pundit_user
    AgentContext.new(current_agent)
  end
end
