RSpec.describe "Admin planning agendas", type: :request do
  let(:organisation) { create(:organisation) }
  let(:agent) { create(:agent, basic_role_in_organisations: [organisation], services: [create(:service)]) }
  let(:agent_in_other_service) { create(:agent, admin_role_in_organisations: [organisation], services: [create(:service)]) }

  before { sign_in agent }

  describe "GET agenda au format JSON" do
    it "renvoie une erreur 403 JSON et non une redirection quand l'agent n'a pas accès à l'agenda demandé" do
      get admin_organisation_planning_agenda_path(organisation_id: organisation.id, agent_id: agent_in_other_service.id, format: :json)
      expect(response).to be_forbidden
      expect(response.parsed_body["errors"]).to be_present
    end
  end
end
