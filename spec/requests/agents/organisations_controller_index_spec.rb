RSpec.describe Agents::OrganisationsController, "#index" do
  let!(:orga_b) { create(:organisation, name: "Bretagne") }
  let!(:orga_a) { create(:organisation, name: "Alsace") }
  let!(:current_agent) { create(:agent, basic_role_in_organisations: [orga_b, orga_a]) }

  before { sign_in current_agent }

  it "renvoie « Toutes » puis les organisations de l'agent, triées par nom" do
    create(:organisation, name: "Autre orga")
    get agents_organisations_path, as: :json
    expect(parsed_response_body[:results]).to eq([
                                                   { "id" => 0, "text" => "Toutes" },
                                                   { "id" => orga_a.id, "text" => "Alsace" },
                                                   { "id" => orga_b.id, "text" => "Bretagne" },
                                                 ])
  end
end
