RSpec.describe Caldav::ExportRdvToCaldavJob do
  let(:agent) { create(:agent, :with_caldav_config) }
  let(:agents_rdv) { create(:agents_rdv, agent:) }

  let(:caldav_client) { instance_double(Calendav::Client, events: caldav_events) }
  let(:caldav_events) { instance_double(Calendav::Clients::EventsClient) }

  def stub_client
    allow_any_instance_of(CaldavConfig).to receive(:caldav_client).and_return(caldav_client) # rubocop:disable RSpec/AnyInstance
  end

  context "quand l'agent n'existe pas" do
    it "ne fait rien" do
      expect(caldav_events).not_to receive(:create)
      agents_rdv # sa création programme elle-même un export
      # Teste le before_perform : sans lui, perform planterait et retry_on programmerait un nouvel essai
      expect { described_class.perform_now(agents_rdv.id, -1) }.not_to have_enqueued_job(described_class)
    end
  end

  context "quand l'agent n'a pas de config caldav" do
    let(:agent) { create(:agent) }

    it "ne fait rien" do
      expect(caldav_client).not_to receive(:events)
      agents_rdv
      expect { described_class.perform_now(agents_rdv.id, agent.id) }.not_to have_enqueued_job(described_class)
    end
  end

  context "quand l'agents_rdv existe sans caldav_url (création)" do
    let(:created_event) { instance_double(Calendav::Event, url: "https://caldav.example.com/event.ics") }

    before do
      stub_client
      allow(caldav_events).to receive(:create).and_return(created_event)
    end

    it "crée l'événement sur le serveur caldav" do
      expect(caldav_events).to receive(:create).with(agent.caldav_config.caldav_agenda_url, "#{agents_rdv.rdv.uuid}.ics", /\ABEGIN:VCALENDAR/)
      described_class.new.perform(agents_rdv.id, agent.id)
    end

    it "enregistre l'url de l'événement créé sur l'agents_rdv" do
      described_class.new.perform(agents_rdv.id, agent.id)
      expect(agents_rdv.reload.caldav_url).to eq("https://caldav.example.com/event.ics")
    end
  end

  context "quand l'agents_rdv existe avec une caldav_url (mise à jour)" do
    let(:agents_rdv) { create(:agents_rdv, agent:, caldav_url: "https://caldav.example.com/event.ics") }

    before do
      stub_client
      allow(caldav_events).to receive(:update)
    end

    it "met à jour l'événement sur le serveur caldav" do
      expect(caldav_events).to receive(:update).with("https://caldav.example.com/event.ics", /\ABEGIN:VCALENDAR/)
      described_class.new.perform(agents_rdv.id, agent.id)
    end
  end

  context "quand l'agents_rdv n'existe plus et qu'un caldav_event_url est fourni (suppression)" do
    let(:caldav_event_url) { "https://caldav.example.com/event.ics" }

    before do
      stub_client
      allow(caldav_events).to receive(:delete)
    end

    it "supprime l'événement sur le serveur caldav" do
      expect(caldav_events).to receive(:delete).with(caldav_event_url)
      described_class.new.perform(-1, agent.id, caldav_event_url:)
    end

    context "et que le serveur répond à la suppression par une erreur" do
      before do
        allow(caldav_events).to receive(:delete).with(caldav_event_url).and_raise(Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(response_status))))
      end

      context "404" do
        let(:response_status) { 404 }

        it "loggue l'info et ne retry pas" do
          expect(Rails.logger).to receive(:info).with("Got a 404 calling DELETE on https://caldav.example.com/event.ics")
          described_class.new.perform(-1, agent.id, caldav_event_url:)
        end
      end

      context "401" do
        let(:response_status) { 401 }

        it "marque la config et prévient l’agent" do
          expect { described_class.perform_now(-1, agent.id, caldav_event_url:) }
            .to change { agent.caldav_config.reload.remote_access_status }.to("unauthorized")
            .and(have_enqueued_mail(Agents::CaldavSyncMailer, :password_rejected))
        end

        it "abandonne le job sans le réessayer" do
          expect(described_class.perform_now(-1, agent.id, caldav_event_url:)).to be_a(Caldav::BaseJob::UnauthorizedError)
          expect(described_class).not_to have_been_enqueued
        end
      end

      context "403" do
        let(:response_status) { 403 }

        it "raises the exception sans marquer la config" do
          expect { described_class.new.perform(-1, agent.id, caldav_event_url:) }.to raise_error(Calendav::RequestError)
          expect(agent.caldav_config.reload).not_to be_unreachable
        end
      end

      context "500" do
        let(:response_status) { 500 }

        it "raises the exception" do
          expect { described_class.new.perform(-1, agent.id, caldav_event_url:) }.to raise_error(Calendav::RequestError, "500 Internal Server Error")
        end
      end
    end
  end

  context "quand l'agents_rdv n'existe plus et qu'aucun caldav_event_url n'est fourni" do
    it "ne fait rien" do
      expect(caldav_client).not_to receive(:events)
      described_class.new.perform(-1, agent.id)
    end
  end

  context "quand la config est cassée" do
    before { agent.caldav_config.update!(remote_access_status: "unauthorized") }

    it "n’est pas enqueuée" do
      agents_rdv
      expect { described_class.perform_later(agents_rdv.id, agent.id) }.not_to have_enqueued_job(described_class)
    end

    it "n’est pas exécutée si elle était déjà enqueuée" do
      expect(caldav_client).not_to receive(:events)
      stub_client
      described_class.perform_now(agents_rdv.id, agent.id)
    end
  end
end
