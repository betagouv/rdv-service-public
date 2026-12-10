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
    get search_admin_organisation_users_path(organisation, term: marie.id.to_s), as: :json
    result = parsed_response_body[:results].sole
    expect(result["id"]).to eq(marie.id)
    expect(result["text"]).to end_with("(ID=#{marie.id})")
  end
end
