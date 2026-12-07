RSpec.describe "WebhookEndpoints API" do
  let(:territory) { create(:territory) }
  let(:organisation) { create(:organisation, territory:) }
  let(:agent) { create(:agent, role_in_territories: [territory], admin_role_in_organisations: [organisation]) }
  let(:oauth_token) { create(:access_token, resource_owner_id: agent.id, application: create(:oauth_application)) }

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

  describe "abonnement aux invitations à prendre rendez-vous" do
    stub_env_with(ALLOWED_WEBHOOK_HOSTS: "ALLOW_ALL_HOSTS")

    it "est retiré si l'agent n'a pas la feature rdv_invitations" do
      post "/api/v1/organisations/#{organisation.id}/webhook_endpoints", headers: oauth_client_headers(oauth_token), as: :json, params: {
        target_url: "https://exemple.fr/webhook", subscriptions: %w[rdv rdv_invitation], secret: "fake_test_secret_123",
      }

      expect(organisation.reload.webhook_endpoints.sole.subscriptions).to eq(["rdv"])
    end

    it "est conservé si l'agent a la feature rdv_invitations" do
      agent.enable_feature!("rdv_invitations")

      post "/api/v1/organisations/#{organisation.id}/webhook_endpoints", headers: oauth_client_headers(oauth_token), as: :json, params: {
        target_url: "https://exemple.fr/webhook", subscriptions: %w[rdv rdv_invitation], secret: "fake_test_secret_123",
      }

      expect(organisation.reload.webhook_endpoints.sole.subscriptions).to eq(%w[rdv rdv_invitation])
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
