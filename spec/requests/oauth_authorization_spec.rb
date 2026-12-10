RSpec.describe "Autorisation OAuth" do
  let(:agent) { create(:agent) }
  let(:oauth_application) { create(:oauth_application, name: "La plateforme de l’inclusion") }

  before { sign_in agent }

  # Si cette spec échoue parce que le flag rdv_invitations n'existe plus,
  # retirer son activation dans after_successful_authorization (config/initializers/doorkeeper.rb)
  it "active les invitations à prendre RDV pour les agents de La plateforme de l’inclusion" do
    post oauth_authorization_path, params: {
      client_id: oauth_application.uid, redirect_uri: oauth_application.redirect_uri.split("\n").first,
      response_type: "code", scope: "write", state: "fakestate",
    }

    expect(agent.reload.feature_enabled?("rdv_invitations")).to be true
  end
end
