RSpec.describe "Super admin agents pages" do
  before { login_as(create(:super_admin), scope: :super_admin) }

  it "affiche le formulaire de création d'un agent" do
    get new_super_admins_agent_path

    expect(response).to have_http_status(:ok)
  end

  it "permet de donner à un agent des espaces à administrer" do
    agent = create(:agent)
    territory = create(:territory)

    get edit_super_admins_agent_path(agent)
    expect(response).to have_http_status(:ok)

    patch super_admins_agent_path(agent), params: { agent: { admin_territory_ids: [territory.id] } }
    expect(agent.reload.admin_territories).to contain_exactly(territory)
  end
end
