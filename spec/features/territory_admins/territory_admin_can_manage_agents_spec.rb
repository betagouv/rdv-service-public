RSpec.describe "territory admin can manage agents", type: :feature do
  let(:territory) { create(:territory, departement_number: "62") }
  let(:organisation) { create(:organisation, territory: territory) }

  describe "listing agents" do
    it "works" do
      zarg = create(:agent, last_name: "Zarg", admin_role_in_organisations: [organisation], admin_in_territories: [territory])
      create(:agent_territorial_access_right, agent: zarg, territory: territory)
      blot = create(:agent, last_name: "Blot", basic_role_in_organisations: [organisation])
      create(:agent_territorial_access_right, agent: blot, territory: territory)
      login_as(zarg, scope: :agent)

      visit admin_territory_agents_path(territory_id: territory.id)
      expect(page).to have_content(zarg.email)
      expect(page).to have_content(blot.email)

      fill_in :q, with: "zarg"
      click_on "Rechercher"
      expect(page).to have_content(zarg.email)
      expect(page).not_to have_content(blot.email)

      fill_in :q, with: "autre"
      click_on "Rechercher"
      expect(page).not_to have_content(zarg.email)
      expect(page).not_to have_content(blot.email)
    end
  end

  describe "inviting an agent" do
    let(:admin) do
      create(:agent, admin_in_territories: [territory], admin_role_in_organisations: [organisation, other_organisation])
    end
    let!(:organisation) { create(:organisation, name: "MDS de Valence", territory: territory) }
    let!(:other_organisation) { create(:organisation, name: "MDS de Chambéry", territory: territory) }
    let!(:service) { create(:service, name: "Service Social", territories: [territory]) }

    before { login_as(admin, scope: :agent) }

    it "works" do
      visit new_admin_territory_agent_path(territory_id: territory.id)
      fill_in "Email", with: "agent@ladrome.fr"
      check "MDS de Valence"
      check "MDS de Chambéry"
      check "Service Social"
      click_on "Envoyer"

      expect(page).to have_content "L’agent agent@ladrome.fr a été invité à rejoindre votre organisation"

      expect(Agent.last).to have_attributes(
        email: "agent@ladrome.fr",
        organisations: [organisation, other_organisation],
        services: [service]
      )
      expect(AgentTerritorialAccessRight.last).to have_attributes(
        agent: Agent.last,
        territory: territory
      )
    end

    context "quand l'espace n'a qu'une organisation et qu'un service" do
      let(:admin) { create(:agent, admin_in_territories: [territory], admin_role_in_organisations: [organisation]) }
      let!(:other_organisation) { nil }

      it "les présélectionne" do
        visit new_admin_territory_agent_path(territory_id: territory.id)
        expect(page).to have_checked_field("MDS de Valence")
        expect(page).to have_checked_field("Service Social")
      end
    end

    context "quand l'espace n'a aucun service" do
      let!(:service) { nil }

      it "n'affiche pas la section des services et permet d'inviter l'agent" do
        visit new_admin_territory_agent_path(territory_id: territory.id)
        expect(page).to have_no_content("Services")

        fill_in "Email", with: "agent@ladrome.fr"
        check "MDS de Valence"
        click_on "Envoyer"

        expect(page).to have_content "L’agent agent@ladrome.fr a été invité à rejoindre votre organisation"
        expect(Agent.last).to have_attributes(email: "agent@ladrome.fr", services: [])
      end
    end

    context "when trying to cheat and invite an agent to an organisation in another territory" do
      let!(:organisation_in_another_territory) { create(:organisation, territory: create(:territory)) }

      it "doesn't add the agent to the other organisation", js: true do
        visit new_admin_territory_agent_path(territory_id: territory.id)
        fill_in "Email", with: "agent@ladrome.fr"
        check "MDS de Valence", allow_label_click: true
        check "Service Social", allow_label_click: true

        # On modifie le html pour simuler une attaque
        page.execute_script("document.querySelector('input[name=\"admin_agent[organisation_ids][]\"][value=\"#{organisation.id}\"]').value = #{organisation_in_another_territory.id}")
        click_on "Envoyer"

        expect(organisation_in_another_territory.agents).to be_empty
      end
    end
  end

  describe "removing an agent from a team" do
    it "works" do
      team_a = create(:team, name: "A", territory: territory)
      team_b = create(:team, name: "B", territory: territory)
      current_agent = create(:agent, admin_role_in_organisations: [organisation], admin_in_territories: [], teams: [team_a])
      agent = create(:agent, admin_role_in_organisations: [organisation], admin_in_territories: [], teams: [team_a, team_b])
      create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_teams: true)
      create(:agent_territorial_access_right, agent: agent, territory: territory)
      login_as(current_agent, scope: :agent)

      visit edit_admin_territory_agent_path(territory_id: territory.id, id: agent.id)
      unselect team_a.name, from: "Équipes"
      expect { click_on "Enregistrer" }.to change { agent.reload.teams }.to([team_b])
    end
  end

  describe "changing agent service" do
    let(:service_a) { create(:service, name: "Service A", territories: [territory]) }
    let(:service_b) { create(:service, name: "Service B", territories: [territory]) }
    let(:service_c) { create(:service, name: "Service C", territories: [territory]) }
    let!(:edited_agent) { create(:agent, admin_role_in_organisations: [organisation], services: [service_a, service_b]) }

    before do
      current_agent = create(:agent, admin_role_in_organisations: [organisation], admin_in_territories: [territory], services: [service_c])
      # l'agent qui édite doit avoir les droits d'édition
      create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_access_rights: true)
      # l'agent édité doit avoir un agent_territorial_access_right car sinon le formulaire plante
      create(:agent_territorial_access_right, agent: edited_agent, territory: territory)

      login_as(current_agent, scope: :agent)
      visit edit_admin_territory_agent_path(territory_id: territory.id, id: edited_agent.id)
    end

    it "allows adding and removing services" do
      select service_c.name, from: "Services"
      unselect service_b.name, from: "Services"
      expect { click_on "Enregistrer les services" }.to change { edited_agent.reload.services.to_set }
        .from([service_a, service_b].to_set)
        .to([service_a, service_c].to_set)
    end

    it "forbids removing a service that still have plages" do
      create(:plage_ouverture, agent: edited_agent, motifs: [create(:motif, service: service_b)])
      unselect service_b.name, from: "Services"
      expect { click_on "Enregistrer les services" }.not_to change { edited_agent.reload.services.to_set }
      expect(page).to have_content("Le retrait du service n'a pu aboutir car l'agent a toujours des plages d'ouverture actives sur le service : Service B")
    end
  end

  describe "un agent appartient à un service désactivé" do
    let!(:service_a) { create(:service, name: "Service A", territories: [territory]) }
    let!(:service_b) { create(:service, name: "Service B") }
    let!(:edited_agent) { create(:agent, admin_role_in_organisations: [organisation], services: [service_b]) }

    before do
      current_agent = create(:agent, admin_role_in_organisations: [organisation], admin_in_territories: [territory], services: [service_a])
      # l'agent qui édite doit avoir les droits d'édition
      create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_access_rights: true)
      # l'agent édité doit avoir un agent_territorial_access_right car sinon le formulaire plante
      create(:agent_territorial_access_right, agent: edited_agent, territory: territory)

      login_as(current_agent, scope: :agent)
      visit edit_admin_territory_agent_path(territory_id: territory.id, id: edited_agent.id)
    end

    it "permet de supprimer le service désactivé de l’agent et le réaffecter à un autre" do
      unselect "Service B (désactivé dans l'espace courant)", from: "Services"
      select "Service A", from: "Services"
      expect { click_on "Enregistrer les services" }.to change { edited_agent.reload.services.to_set }
        .from([service_b])
        .to([service_a])
    end
  end

  describe "setting access rights" do
    let(:current_agent) do
      create(:agent, admin_in_territories: [territory])
    end

    it "allows modifying them" do
      login_as(current_agent, scope: :agent)
      create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_access_rights: true)

      agent = create(:agent, basic_role_in_organisations: [organisation])
      create(:agent_territorial_access_right, agent: agent, territory: territory)

      visit edit_admin_territory_agent_path(territory_id: territory.id, id: agent.id)
      check "Autorisé à créer, supprimer, modifier des équipes"

      click_on "Enregistrer les droits d'accès", match: :first
      expect(page).to have_content "Droits d'accès mis à jour"
    end
  end

  describe "organisations dont l'administrateur de l'espace n'est pas membre" do
    let!(:organisation) { create(:organisation, name: "MDS de Valence", territory: territory) }
    let!(:non_member_organisation) { create(:organisation, name: "MDS de Chambéry", territory: territory) }
    let!(:closed_organisation) { create(:organisation, name: "MDS fermée", territory: territory, disabled_at: Time.zone.now) }
    let!(:admin) { create(:agent, admin_in_territories: [territory], admin_role_in_organisations: [organisation]) }
    let!(:access_right) { create(:agent_territorial_access_right, agent: admin, territory: territory, allow_to_invite_agents: true) }
    let!(:agent) { create(:agent, last_name: "Blot", basic_role_in_organisations: [organisation]) }
    let!(:agent_access_right) { create(:agent_territorial_access_right, agent: agent, territory: territory) }

    before { login_as(admin, scope: :agent) }

    it "les propose lors de l'invitation d'un agent" do
      visit new_admin_territory_agent_path(territory_id: territory.id)
      expect(page).to have_field("MDS de Valence")
      expect(page).to have_field("MDS de Chambéry")
      expect(page).to have_no_field("MDS fermée")
    end

    it "permet d'y affecter un agent" do
      visit edit_admin_territory_agent_path(territory, agent)
      expect(page).to have_no_select("agent_role[organisation_id]", with_options: ["MDS fermée"])
      select "MDS de Chambéry", from: "agent_role[organisation_id]"
      click_on "Affecter cette organisation"

      expect(page).to have_content("Les permissions de l'agent ont été mises à jour")
      expect(agent.reload.organisations).to contain_exactly(organisation, non_member_organisation)
    end

    it "permet de s'y affecter soi-même" do
      visit edit_admin_territory_agent_path(territory, admin)
      select "MDS de Chambéry", from: "agent_role[organisation_id]"
      click_on "Affecter cette organisation"

      expect(page).to have_content("Les permissions de l'agent ont été mises à jour")
      expect(admin.reload.organisations).to contain_exactly(organisation, non_member_organisation)
    end
  end
end
