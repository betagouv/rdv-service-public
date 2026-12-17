RSpec.describe "WebhookEndpoints API" do
  let(:territory) { create(:territory) }
  let(:organisation) { create(:organisation, territory:) }
  let(:agent) { create(:agent, admin_in_territories: [territory], admin_role_in_organisations: [organisation]) }
  let(:oauth_token) { create(:access_token, resource_owner_id: agent.id, application: create(:oauth_application)) }

  describe "#create" do
    stub_env_with(ALLOWED_WEBHOOK_HOSTS: "ALLOW_ALL_HOSTS")

    it "enregistre l'application qui crée le webhook" do
      post "/api/v1/organisations/#{organisation.id}/webhook_endpoints", headers: oauth_client_headers(oauth_token), as: :json, params: {
        target_url: "https://exemple.fr/webhook", subscriptions: [:rdv_invitation], secret: "fake_test_secret_123",
      }

      expect(response).to have_http_status(:ok)
      expect(organisation.reload.webhook_endpoints.sole.oauth_application).to eq(oauth_token.application)
    end
  end

  describe "#create avec un domaine non autorisé" do
    stub_env_with(ALLOWED_WEBHOOK_HOSTS: "rdvi.gouv.fr")

    it "refuse la création" do
      post "/api/v1/organisations/#{organisation.id}/webhook_endpoints", headers: oauth_client_headers(oauth_token), as: :json, params: {
        target_url: "https://exemple.fr/webhook_rdv_service_public", subscriptions: [:rdv], secret: "fake_test_secret_123",
      }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(parsed_response_body["error_messages"]).to eq(["target_url « exemple.fr » ne fait pas partie des domaines autorisés pour les webhooks. Contactez-nous pour ajouter votre domaine."])
      expect(organisation.reload.webhook_endpoints).to be_blank
    end
  end

  describe "mail prévenant les admins d'une nouvelle URL" do
    stub_env_with(ALLOWED_WEBHOOK_HOSTS: "ALLOW_ALL_HOSTS")

    let(:application) { create(:oauth_application, redirect_uri: "https://partenaire.fr/callback\r\nhttps://demo.partenaire.fr/callback") }
    let(:oauth_token) { create(:access_token, resource_owner_id: agent.id, application:) }

    def create_webhook(target_url)
      post "/api/v1/organisations/#{organisation.id}/webhook_endpoints", headers: oauth_client_headers(oauth_token), as: :json, params: {
        target_url:, subscriptions: [:rdv], secret: "fake_test_secret_123",
      }
      expect(response).to have_http_status(:ok)
    end

    context "quand l'application a créé l'organisation" do
      before { create(:external_reference, item: organisation, oauth_application: application, territory:) }

      it "n'est pas envoyé pour une URL sur le domaine de l'application" do
        expect { create_webhook("https://partenaire.fr/webhook") }
          .not_to have_enqueued_mail(Agents::WebhookMailer, :new_webhook_url)
      end

      it "est envoyé pour une URL sur un autre domaine" do
        expect { create_webhook("https://exemple.fr/webhook") }
          .to have_enqueued_mail(Agents::WebhookMailer, :new_webhook_url)
      end
    end

    context "quand c'est une autre application qui a créé l'organisation" do
      before { create(:external_reference, item: organisation, oauth_application: create(:oauth_application), territory:) }

      it "est envoyé, même pour une URL sur le domaine de l'application" do
        expect { create_webhook("https://partenaire.fr/webhook") }
          .to have_enqueued_mail(Agents::WebhookMailer, :new_webhook_url)
      end
    end
  end
end
