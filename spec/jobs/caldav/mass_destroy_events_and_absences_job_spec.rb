RSpec.describe Caldav::MassDestroyEventsAndAbsencesJob do
  let(:agent) { create(:agent, :with_caldav_config) }
  let(:caldav_client) { instance_double(Calendav::Client, events: caldav_events) }
  let(:caldav_events) { instance_double(Calendav::Clients::EventsClient) }

  before do
    agent.caldav_config.update!(caldav_disconnect_started_at: Time.zone.now)
    allow_any_instance_of(CaldavConfig).to receive(:caldav_client).and_return(caldav_client) # rubocop:disable RSpec/AnyInstance
    allow(caldav_events).to receive(:delete)
  end

  context "quand l'agent a des RDV" do
    let!(:agents_rdv) { create(:agents_rdv, agent:, caldav_url: "https://caldav.example.com/event.ics") }

    it "supprime les événements caldav des agents_rdv" do
      expect(caldav_events).to receive(:delete).with("https://caldav.example.com/event.ics")
      described_class.new.perform(agent)
    end

    it "vide le caldav_url des agents_rdv" do
      described_class.new.perform(agent)
      expect(agents_rdv.reload.caldav_url).to be_nil
    end

    context "quand le serveur répond 404 à la suppression d'un événement" do
      before do
        allow(caldav_events).to receive(:delete)
          .with("https://caldav.example.com/event.ics")
          .and_raise(Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(404))))
      end

      it "ignore l'erreur" do
        expect { described_class.new.perform(agent) }.not_to raise_error
      end
    end
  end

  it "supprime les external_calendar_events et la config caldav de l'agent" do
    ExternalCalendarEvent.create!(agent:, url: "1234", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 1.hour)

    described_class.new.perform(agent)

    expect(ExternalCalendarEvent.where(agent:)).to be_empty
    expect(agent.reload.caldav_config).to be_nil
  end

  # Les erreurs 401 adviennent lorsque l'auth échoue (mot de passe applicatif révoqué, compte CalDAV supprime, etc).
  # Les erreurs 403 adviennent lorsque le compte authentifié n'a pas les droits (calendrier supprimé par exemple).
  [401, 403].each do |fatal_http_response_code|
    context "quand le serveur distant est en erreur fatale (#{fatal_http_response_code})" do
      before do
        allow(caldav_events).to receive(:delete)
          .and_raise(Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(fatal_http_response_code))))
      end

      it "abandonne les suppressions distantes mais procède aux suppressions locales (export et import)" do
        create_list(:agents_rdv, 2, agent:, caldav_url: "https://caldav.example.com/event.ics")
        ExternalCalendarEvent.create!(agent:, url: "1234", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 1.hour)

        described_class.new.perform(agent)

        expect(agent.agents_rdvs.where.not(caldav_url: nil).count).to eq(0)
        expect(ExternalCalendarEvent.where(agent:).count).to eq(0)
      end
    end
  end

  context "quand la config a été supprimée à la main puis recréée avant un retry" do
    before { agent.caldav_config.update!(caldav_disconnect_started_at: nil) }

    it "ne touche pas à la nouvelle configuration" do
      create(:agents_rdv, agent:, caldav_url: "https://caldav.example.com/event.ics")

      described_class.new.perform(agent)

      expect(caldav_events).not_to have_received(:delete)
      expect(agent.reload.caldav_config).to be_present
    end
  end

  it "broadcast la nouvelle aux agendas" do
    expect(AgendaChannel).to receive(:broadcast_to).with(agent.id, model: "ExternalCalendarEvent").and_call_original
    described_class.new.perform(agent)
  end

  describe "à l'enqueue" do
    before { agent.caldav_config.update!(caldav_disconnect_started_at: nil) }

    it "enregistre le début de la déconnexion sur la config caldav de l'agent" do
      travel_to(Time.zone.parse("2026-03-10 10:00")) do
        expect { described_class.perform_later(agent) }
          .to change { agent.caldav_config.reload.caldav_disconnect_started_at }
          .from(nil).to(Time.zone.parse("2026-03-10 10:00"))
      end
    end

    it "ne plante pas quand l'agent n'a pas de config caldav" do
      expect { described_class.perform_later(create(:agent)) }.not_to raise_error
    end
  end
end
