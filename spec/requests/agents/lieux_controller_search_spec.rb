RSpec.describe Agents::LieuxController, "#search" do
  let!(:organisation) { create(:organisation, name: "CCAS") }
  let!(:current_agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let!(:mairie) { create(:lieu, name: "Mairie annexe", organisation:) }
  let!(:maison) { create(:lieu, name: "Maison des solidarités", organisation:) }

  before { sign_in current_agent }

  it "renvoie les lieux groupés par organisation, triés par nom" do
    get search_agents_lieux_path(organisation_id: organisation.id), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([mairie.id, maison.id])
    expect(parsed_response_body[:results].first).to include("group" => "CCAS", "text" => "Mairie annexe")
  end

  it "filtre sur le terme sans tenir compte des accents" do
    get search_agents_lieux_path(organisation_id: organisation.id, term: "solidarites"), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([maison.id])
  end

  it "ne renvoie pas les lieux désactivés" do
    mairie.update!(availability: :disabled)
    get search_agents_lieux_path(organisation_id: organisation.id), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([maison.id])
  end

  it "ne renvoie pas les lieux d'une organisation à laquelle l'agent n'a pas accès" do
    other = create(:lieu, name: "Mairie secrète", organisation: create(:organisation))
    get search_agents_lieux_path(organisation_id: [organisation.id, other.organisation_id], term: "mairie"), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([mairie.id])
  end
end
