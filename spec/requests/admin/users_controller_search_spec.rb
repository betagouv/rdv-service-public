RSpec.describe Admin::UsersController, "#search" do
  let!(:organisation) { create(:organisation) }
  let!(:current_agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let!(:marie) { create(:user, first_name: "Marie", last_name: "Denis", organisations: [organisation]) }

  before { sign_in current_agent }

  it "trouve un usager par son nom, sans suffixe d'ID" do
    get search_admin_organisation_users_path(organisation, term: "denis"), as: :json
    expect(parsed_response_body[:results].sole["text"]).to start_with("DENIS Marie")
    expect(parsed_response_body[:results].sole["text"]).not_to include("ID=")
  end

  it "indique l'ID en suffixe du libellé quand l'usager est trouvé par son ID" do
    # la recherche par ID exige au moins 3 chiffres (cf. TextSearch.looks_like_an_id?) : on fixe l'ID
    jean = create(:user, id: 123_456, first_name: "Jean", last_name: "Martin", organisations: [organisation])
    get search_admin_organisation_users_path(organisation, term: "123456"), as: :json
    result = parsed_response_body[:results].sole
    expect(result["id"]).to eq(jean.id)
    expect(result["text"]).to end_with("(ID=123456)")
  end

  context "avec plusieurs organisations (scoped_organisation_ids)" do
    let!(:autre_orga) { create(:organisation, territory: organisation.territory) }
    let!(:current_agent) { create(:agent, basic_role_in_organisations: [organisation, autre_orga]) }
    let!(:paul) { create(:user, first_name: "Paul", last_name: "Denis", organisations: [autre_orga]) }
    let!(:hors_perimetre) { create(:user, first_name: "Jeanne", last_name: "Denis", organisations: [create(:organisation, territory: organisation.territory)]) }

    def result_ids(**params)
      get search_admin_organisation_users_path(organisation, term: "denis", **params), as: :json
      parsed_response_body[:results].pluck("id")
    end

    it "ne cherche que dans l'organisation du chemin sans paramètre" do
      expect(result_ids).to contain_exactly(marie.id)
    end

    it "cherche dans les organisations demandées" do
      expect(result_ids(scoped_organisation_ids: [organisation.id, autre_orga.id])).to contain_exactly(marie.id, paul.id)
    end

    it "traite 0 comme « toutes mes organisations », sans jamais sortir de leur périmètre" do
      expect(result_ids(scoped_organisation_ids: [0])).to contain_exactly(marie.id, paul.id)
    end
  end
end
