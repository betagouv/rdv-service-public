RSpec.describe Agents::CaldavSyncController, type: :controller do
  render_views

  let(:agent) { create(:agent) }
  let(:caldav_client) { instance_double(Calendav::Client) }
  let(:caldav_events) { instance_double(Calendav::Clients::EventsClient) }
  let(:caldav_calendars) { instance_double(Calendav::Clients::CalendarsClient) }

  let(:caldav_params) do
    {
      caldav_username: "user@example.fr",
      caldav_password: "secret",
      caldav_agenda_url: "https://caldav.example.fr/dav/calendars/user/default",
    }
  end

  before do
    sign_in agent
    allow_any_instance_of(CaldavConfig).to receive(:caldav_client).and_return(caldav_client) # rubocop:disable RSpec/AnyInstance
    allow(caldav_client).to receive(:principal_url).and_return("https://caldav.example.fr/dav/principals/user")
    allow(caldav_client).to receive(:events).and_return(caldav_events)
    allow(caldav_client).to receive(:calendars).and_return(caldav_calendars)
    allow(caldav_calendars).to receive(:find).and_return(instance_double(Calendav::Calendar, sync_token: "some-sync-token", ctag: nil))
    allow(caldav_events).to receive(:create).and_return(instance_double(Calendav::Event, url: "https://caldav.example.fr/dav/calendars/user/default/test.ics"))
    allow(caldav_events).to receive(:delete)
  end

  describe "#show" do
    it "rend la page de configuration" do
      get :show
      expect(response).to have_http_status(:ok)
    end

    it "pré-remplit le sélecteur de couleur avec la couleur par défaut des indisponibilités" do
      get :show
      color_input = Capybara.string(response.body).find("#caldav_calendar_color")
      expect(color_input[:type]).to eq("color")
      expect(color_input[:value]).to eq(AbsencesHelper::CALENDAR_BACKGROUND_COLOR_HEX)
    end
  end

  describe "#update" do
    context "quand l’authentification, la lecture et l’écriture réussissent" do
      it "enregistre les identifiants et lance l’export en masse" do
        expect(Caldav::MassExportEventToCaldavJob).to receive(:perform_later).with(agent)

        put :update, params: caldav_params

        expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
        expect(agent.caldav_config.reload.caldav_username).to eq("user@example.fr")
        expect(agent.caldav_config.reload.caldav_agenda_url).to eq("https://caldav.example.fr/dav/calendars/user/default")
        expect(flash[:success]).to eq("La synchronisation avec votre agenda CalDAV user@example.fr est activée.")
      end

      it "ne met pas de message d’erreur en flash" do
        put :update, params: caldav_params
        expect(flash[:alert]).to be_nil
      end
    end

    context "quand l’authentification échoue" do
      before do
        allow(caldav_client).to receive(:principal_url).and_raise(StandardError.new("401 Unauthorized"))
      end

      it "affiche un message d’erreur d’authentification" do
        put :update, params: caldav_params

        expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
        expect(flash[:alert]).to eq("L’authentification a échoué. Veuillez vérifier votre identifiant et votre mot de passe.")
      end

      it "ne sauvegarde pas les identifiants" do
        put :update, params: caldav_params
        expect(agent.caldav_config).to be_nil
      end
    end

    context "quand la lecture du calendrier échoue" do
      before do
        allow(caldav_calendars).to receive(:find).and_raise(StandardError.new("404 Not Found"))
      end

      it "affiche un message d’erreur de lecture" do
        put :update, params: caldav_params

        expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
        expect(flash[:alert]).to eq("L’accès en lecture au calendrier a échoué. Veuillez vérifier l’URL de l’agenda.")
      end

      it "ne sauvegarde pas les identifiants" do
        put :update, params: caldav_params
        expect(agent.caldav_config).to be_nil
      end
    end

    context "quand le serveur CalDAV ne supporte pas le sync-token mais fournit un ctag (Zimbra typiquement)" do
      before do
        allow(caldav_calendars).to receive(:find).and_return(instance_double(Calendav::Calendar, sync_token: nil, ctag: "1-32"))
      end

      it "enregistre les identifiants" do
        put :update, params: caldav_params

        expect(flash[:alert]).to be_nil
        expect(agent.caldav_config.reload.caldav_username).to eq("user@example.fr")
        expect(agent.caldav_config.reload.caldav_ctag).to be_nil # le ctag n'est pas persisté à ce moment, mais lors de la première synchro
      end
    end

    context "quand le serveur CalDAV ne supporte pas la synchronisation incrémentale (ni sync-token, ni ctag)" do
      before do
        allow(caldav_calendars).to receive(:find).and_return(instance_double(Calendav::Calendar, sync_token: nil, ctag: nil))
      end

      it "affiche un message d’erreur dédié" do
        put :update, params: caldav_params

        expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
        expect(flash[:alert]).to eq(
          "Votre serveur CalDAV ne supporte pas la synchronisation incrémentale (sync-token ou ctag), requise pour connecter " \
          "votre agenda à RDV Service Public. Veuillez contacter votre fournisseur d’agenda ou utiliser un autre serveur CalDAV."
        )
      end

      it "ne sauvegarde pas les identifiants" do
        put :update, params: caldav_params
        expect(agent.caldav_config).to be_nil
      end
    end

    context "quand l’écriture dans le calendrier échoue" do
      before do
        allow(caldav_events).to receive(:create).and_raise(StandardError.new("403 Forbidden"))
      end

      it "affiche un message d’erreur d’écriture" do
        put :update, params: caldav_params

        expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
        expect(flash[:alert]).to eq("L’accès en écriture au calendrier a échoué. Veuillez vérifier vos droits d’accès à l’agenda.")
      end

      it "ne sauvegarde pas les identifiants" do
        put :update, params: caldav_params
        expect(agent.caldav_config).to be_nil
      end
    end
  end

  describe "#update_password" do
    let(:agent) { create(:agent, :with_caldav_config) }

    before { agent.caldav_config.update!(remote_access_status: :unauthorized) }

    def update_password
      patch :update_password, params: { caldav_password: "nouveau_mot_de_passe" }
      agent.caldav_config.reload
    end

    it "répare la config et relance la synchro quand le nouveau mot de passe fonctionne" do
      expect { update_password }
        .to have_enqueued_job(Caldav::ImportAbsencesFromCaldavJob).with(agent.id)
        .and have_enqueued_job(Caldav::MassExportEventToCaldavJob).with(agent)

      expect(agent.caldav_config).to have_attributes(remote_access_status: "ok", caldav_password: "nouveau_mot_de_passe")
    end

    it "ne change rien quand le nouveau mot de passe est refusé" do
      allow(caldav_client).to receive(:principal_url).and_raise(StandardError.new("401 Unauthorized"))
      update_password

      expect(agent.caldav_config).to have_attributes(remote_access_status: "unauthorized", caldav_password: "mot_de_passe_factice")
      expect(flash[:alert]).to include("L’authentification a échoué")
    end

    it "passe la config en forbidden quand l’accès au calendrier est refusé" do
      error = Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(403)))
      allow(caldav_calendars).to receive(:find).and_raise(error)
      update_password

      expect(agent.caldav_config).to have_attributes(remote_access_status: "forbidden", caldav_password: "nouveau_mot_de_passe")
    end

    it "est sans effet sur une config forbidden" do
      agent.caldav_config.update!(remote_access_status: :forbidden)
      update_password

      expect(agent.caldav_config).to have_attributes(remote_access_status: "forbidden", caldav_password: "mot_de_passe_factice")
    end
  end

  describe "#show avec une config cassée" do
    let(:agent) { create(:agent, :with_caldav_config) }

    it "propose de saisir un nouveau mot de passe après une 401" do
      agent.caldav_config.update!(remote_access_status: :unauthorized)
      get :show
      expect(response.body).to include("Mettre à jour le mot de passe")
    end

    it "propose de supprimer la configuration après une 403" do
      agent.caldav_config.update!(remote_access_status: :forbidden)
      get :show
      expect(response.body).to include("nous ne pourrons pas supprimer")
      expect(response.body).not_to include("Mettre à jour le mot de passe")
    end
  end

  describe "#destroy" do
    let(:agent) { create(:agent, :with_caldav_config) }

    it "active le flag de déconnexion et lance le job de nettoyage" do
      expect { delete :destroy }.to have_enqueued_job(Caldav::MassDestroyEventsAndAbsencesJob).with(agent)

      expect(response).to redirect_to(agents_calendar_sync_caldav_sync_path)
      expect(agent.caldav_config.reload.caldav_disconnect_started_at.present?).to be(true)
    end
  end
end
