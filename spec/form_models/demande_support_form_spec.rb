RSpec.describe DemandeSupportForm do
  subject(:form) { described_class.new(**attributes) }

  context "tous les attributs présents" do
    let(:attributes) do
      {
        current_domain: Domain::RDV_SERVICE_PUBLIC,
        role: "usager",
        sujet: "Je suis perdue",
        first_name: "Jeanne",
        last_name: "Jacques",
        phone_number: "0603040506",
        email: "jean@pol.fr",
        message: "Je suis perdue, aidez-moi !\nJe ne retrouve pas mon mot de passe. Merci. JJ.",
      }
    end

    it { is_expected.to be_valid }

    describe "#submit" do
      stub_env_with ZAMMAD_API_TOKEN: "abcd1234efgh"

      let(:headers) { { "Content-Type": "application/json" } }
      let!(:user_creation) do
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users")
          .to_return(status: 201, headers:, body: %({ "id": 445 }))
      end
      let!(:ticket_creation) do
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
          .to_return(status: 201, headers:, body: %({ "id": 1123 }))
      end

      before do
        stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
          .with(query: hash_including({}))
          .to_return(status: 200, headers:, body: "[]")
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tags/add").to_return(status: 201)
      end

      it "crée le contact puis le ticket" do
        expect(form.submit).to be(true)

        expect(user_creation).to have_been_requested
        expect(ticket_creation.with(body: hash_including("customer_id" => 445, "group" => "Users", "title" => "Je suis perdue"))).to have_been_requested
      end

      [400, 401, 403, 422, 500].each do |status|
        it "ajoute une erreur et alerte Sentry quand Zammad répond #{status}" do
          stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users").to_return(status:)

          expect(form.submit).to be(false)
          expect(form.errors[:base].first).to include("n’a pas pu être envoyée")
          expect(sentry_events.size).to eq(1)
          expect(ticket_creation).not_to have_been_requested
        end
      end

      it "gère l’absence de réponse de Zammad" do
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets").to_timeout

        expect(form.submit).to be(false)
        expect(form.errors[:base]).to be_present
      end
    end
  end

  context "un attribut manquant" do
    let(:attributes) do
      {
        current_domain: Domain::RDV_SERVICE_PUBLIC,
        role: "usager",
        sujet: "Je suis perdue",
        first_name: "Jeanne",
        # missing last name
        phone_number: "0603040506",
        email: "jean@pol.fr",
        message: "Je suis perdue, aidez-moi !\nJe ne retrouve pas mon mot de passe. Merci. JJ.",
      }
    end

    it { is_expected.not_to be_valid }

    it "n’appelle pas Zammad" do
      expect(form.submit).to be(false) # WebMock ferait échouer le test en cas d’appel à Zammad
    end
  end

  context "le message est trop long" do
    let(:attributes) do
      {
        current_domain: Domain::RDV_SERVICE_PUBLIC,
        role: "usager",
        sujet: "Je suis perdue",
        first_name: "Jeanne",
        last_name: "Jacques",
        phone_number: "0603040506",
        email: "jean@pol.fr",
        message: "Je suis perdue, aidez-moi !\nJe ne retrouve pas mon mot de passe. Merci. JJ." * 10_000,
      }
    end

    it { is_expected.not_to be_valid }

    it "n’appelle pas Zammad" do
      expect(form.submit).to be(false) # WebMock ferait échouer le test en cas d’appel à Zammad
      expect(form.errors[:message]).to include("est trop long (pas plus de 9000 caractères)")
    end
  end

  context "le mail n'est pas valide" do
    let(:attributes) do
      {
        current_domain: Domain::RDV_SERVICE_PUBLIC,
        role: "usager",
        sujet: "Je suis perdue",
        first_name: "Jeanne",
        last_name: "Jacques",
        phone_number: "0603040506",
        email: "cecin’estpasunemail",
        message: "Je suis perdue, aidez-moi !\nJe ne retrouve pas mon mot de passe. Merci. JJ.",
      }
    end

    it { is_expected.not_to be_valid }

    it "n’appelle pas Zammad" do
      expect(form.submit).to be(false) # WebMock ferait échouer le test en cas d’appel à Zammad
      expect(form.errors[:email]).to include("n'est pas valide")
    end
  end
end
