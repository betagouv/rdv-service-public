RSpec.describe CreateZammadTicketJob do
  stub_env_with ZAMMAD_API_TOKEN: "abcd1234efgh"

  let(:arguments) do
    {
      sender_role: "usager", email: "jeanne@exemple.fr", phone_number: nil,
      first_name: "Jeanne", last_name: "Martin", subject: "Sujet", body: "Message",
    }
  end
  let!(:user_creation) do
    stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users")
      .to_return(status: 201, headers:, body: %({ "id": 445 }))
  end
  let!(:ticket_creation) do
    stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
      .to_return(status: 201, headers:, body: %({ "id": 1123 }))
  end
  let(:headers) { { "Content-Type": "application/json" } }

  let(:alert_message) { "⚠️ Attention : échec fatal à la création d'un ticket Zammad (job discarded)" }
  let(:alerts) { sentry_events.select { |event| event.message == alert_message } }

  before do
    stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
      .with(query: hash_including({}))
      .to_return(status: 200, headers:, body: "[]")
  end

  context "quand tout se passe bien" do
    it "crée le contact puis le ticket, sans retry" do
      expect { described_class.perform_now(**arguments) }.not_to have_enqueued_job

      expect(user_creation).to have_been_requested
      expect(ticket_creation.with(body: hash_including("customer_id" => 445, "group" => "Users", "title" => "Sujet"))).to have_been_requested
    end
  end

  [400, 401, 403, 422].each do |status|
    context "quand Zammad répond #{status}" do
      before { stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users").to_return(status:) }

      it "abandonne le job sans retry et alerte Sentry" do
        expect { described_class.perform_now(**arguments) }.not_to have_enqueued_job

        expect(ticket_creation).not_to have_been_requested
        expect(alerts.map(&:level)).to eq([:error])
      end
    end
  end

  context "quand Zammad échoue à la création du ticket" do
    before { stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets").to_return(status: 500) }

    it "programme un retry" do
      expect { described_class.perform_now(**arguments) }.to have_enqueued_job(described_class)
    end
  end

  describe "alerte Sentry à l'abandon du job" do
    before { stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets").to_return(status: 500) }

    it "envoie une seule alerte, après la 13ème tentative" do
      expect do
        perform_enqueued_jobs { described_class.perform_later(**arguments) }
      end.to raise_error(/status 500/) # perform_enqueued_jobs encapsule l'erreur d'origine

      expect(a_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")).to have_been_made.times(13)
      expect(alerts.map(&:level)).to eq([:error])
      expect(alerts.first.fingerprint).to eq(["CreateZammadTicketJobDiscarded"])
    end

    it "n'envoie pas d'alerte tant qu'un retry est possible" do
      described_class.perform_now(**arguments)

      expect(alerts).to be_empty
    end
  end
end
