RSpec.describe Agents::MotifsController, "#search" do
  let!(:organisation) { create(:organisation) }
  let!(:service) { create(:service, name: "Social") }
  let!(:current_agent) { create(:agent, basic_role_in_organisations: [organisation], service: service) }
  let!(:motif_cafe) { create(:motif, name: "Café des parents", organisation:, service:) }
  let!(:motif_bilan) { create(:motif, name: "Bilan de santé", organisation:, service:) }

  before { sign_in current_agent }

  it "renvoie les motifs groupés par service, triés par nom" do
    get search_agents_motifs_path(organisation_id: organisation.id), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([motif_bilan.id, motif_cafe.id])
    expect(parsed_response_body[:results].first).to include("group" => "Social")
  end

  it "filtre sur le terme, sans tenir compte des accents ni de la casse" do
    get search_agents_motifs_path(organisation_id: organisation.id, term: "cafe"), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([motif_cafe.id])
  end

  it "n'interprète pas les jokers LIKE" do
    get search_agents_motifs_path(organisation_id: organisation.id, term: "%"), as: :json
    expect(parsed_response_body[:results]).to eq([])
  end

  it "ne renvoie pas les motifs d'une organisation à laquelle l'agent n'a pas accès" do
    other_motif = create(:motif, name: "Café secret", organisation: create(:organisation), service:)
    get search_agents_motifs_path(organisation_id: [organisation.id, other_motif.organisation_id], term: "café"), as: :json
    expect(parsed_response_body[:results].pluck("id")).to eq([motif_cafe.id])
  end

  it "ne renvoie pas les motifs d'un autre service de l'agent" do
    other = create(:motif, name: "Café RSA", organisation:, service: create(:service))
    get search_agents_motifs_path(organisation_id: organisation.id, term: "café"), as: :json
    expect(parsed_response_body[:results].pluck("id")).not_to include(other.id)
  end

  it "limite le nombre de résultats" do
    stub_const("OrganisationsFilteredSearch::MAX_RESULTS", 1)
    get search_agents_motifs_path(organisation_id: organisation.id), as: :json
    expect(parsed_response_body[:results].size).to eq(1)
  end

  it "inclut les motifs d'autres services pour lesquels l'agent a un RDV en binôme" do
    other_service = create(:service)
    motif_binome = create(:motif, name: "Parcours", organisation:, service: other_service)
    create(:motif, name: "Rencontre", organisation:, service: other_service)
    agent2 = create(:agent, basic_role_in_organisations: [organisation], service: other_service)
    create(:rdv, motif: motif_binome, agents: [agent2, current_agent], organisation:)

    get search_agents_motifs_path(organisation_id: organisation.id), as: :json
    expect(parsed_response_body[:results].pluck("id")).to contain_exactly(motif_cafe.id, motif_bilan.id, motif_binome.id)
  end
end
