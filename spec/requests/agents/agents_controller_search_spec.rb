RSpec.describe Agents::AgentsController, "#search" do
  let!(:territory) { create(:territory) }
  let!(:organisation) { create(:organisation, territory: territory) }
  let!(:current_agent) { create(:agent, first_name: "Martine", last_name: "Validay", admin_role_in_organisations: [organisation]) }

  before do
    sign_in current_agent
  end

  it "works" do
    # The policy is tested separately, but let's make sure it is used.
    expect(Agent::AgentPolicy::Scope).to receive(:new).and_call_original

    francis = create(:agent, first_name: "Francis", last_name: "Factice", admin_role_in_organisations: [organisation])
    get search_agents_agents_path(organisation_id: organisation, term: "fra"), as: :json
    expect(parsed_response_body[:results]).to eq([{ "id" => francis.id, "text" => "FACTICE Francis" }])
  end

  context "quand un des agents n'a pas encore accepté son invitation" do
    let!(:unconfirmed_agent) { create(:agent, :not_confirmed, email: "francis@exemple.fr", admin_role_in_organisations: [organisation]) }

    it "renvoie son adresse mail" do
      get search_agents_agents_path(organisation_id: organisation, term: "fra"), as: :json
      expect(parsed_response_body[:results]).to include({ "id" => unconfirmed_agent.id, "text" => unconfirmed_agent.email })
    end
  end

  context "quand un agent est présent dans plusieurs de mes orgas" do
    let!(:orga_1) { create(:organisation) }
    let!(:orga_2) { create(:organisation) }
    let!(:current_agent) { create(:agent, first_name: "Martine", last_name: "Validay", admin_role_in_organisations: [orga_1, orga_2]) }
    let!(:francis) { create(:agent, first_name: "Francis", last_name: "Factice", basic_role_in_organisations: [orga_1, orga_2]) }

    it "ne s'affiche qu'une seule fois dans la liste" do
      get search_agents_agents_path(organisation_id: [orga_1, orga_2], term: "francis fac"), as: :json
      expect(parsed_response_body[:results].sole).to match({ "id" => francis.id, "text" => "FACTICE Francis" })
    end
  end

  it "limite le nombre de résultats" do
    stub_const("Agents::AgentsController::MAX_RESULTS", 2)
    create_list(:agent, 3, basic_role_in_organisations: [organisation])
    get search_agents_agents_path(organisation_id: organisation), as: :json
    expect(parsed_response_body[:results].size).to eq(2)
  end

  context "avec plusieurs organisations" do
    let!(:orga_1) { create(:organisation) }
    let!(:orga_2) { create(:organisation) }
    let!(:current_agent) { create(:agent, admin_role_in_organisations: [orga_1, orga_2]) }
    let!(:agent_1) { create(:agent, first_name: "Alice", last_name: "Un", basic_role_in_organisations: [orga_1]) }
    let!(:agent_2) { create(:agent, first_name: "Bob", last_name: "Deux", basic_role_in_organisations: [orga_2]) }

    it "restreint aux organisations demandées" do
      get search_agents_agents_path(organisation_id: [orga_1.id]), as: :json
      ids = parsed_response_body[:results].pluck("id")
      expect(ids).to include(agent_1.id)
      expect(ids).not_to include(agent_2.id)
    end

    it "traite 0 comme « toutes les organisations »" do
      get search_agents_agents_path(organisation_id: [0]), as: :json
      expect(parsed_response_body[:results].pluck("id")).to include(agent_1.id, agent_2.id)
    end
  end
end
