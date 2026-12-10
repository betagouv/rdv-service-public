RSpec.describe "Super admin agents pages" do
  before { login_as(create(:super_admin), scope: :super_admin) }

  # TODO: supprimer cette page si personne ne l'utilise
  it "affiche le formulaire de création d'un agent" do
    get new_super_admins_agent_path

    expect(response).to have_http_status(:ok)
  end

  it "affiche le formulaire d'édition d'un admin d'espace" do
    territory = create(:territory)
    agent = create(:agent, admin_in_territories: [territory])

    get edit_super_admins_agent_path(agent)

    expect(response).to have_http_status(:ok)
  end
end
