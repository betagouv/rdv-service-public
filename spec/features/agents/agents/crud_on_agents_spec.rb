RSpec.describe "Agents can be managed by organisation admins" do
  let(:territory) { create(:territory) }
  let(:pmi) { create(:service, name: "PMI", territories: [territory]) }
  let(:other_service) { create(:service, territories: []) }
  let(:organisation1) { create(:organisation, territory: territory) }
  let(:organisation2) { create(:organisation, territory: territory) }
  let(:organisation_admin) { create(:agent, service: pmi, admin_role_in_organisations: [organisation1, organisation2]) }

  around { |example| perform_enqueued_jobs { example.run } }

  context "inviting an agent in an existing service" do
    stub_env_for_proconnect

    before do
      login_as(organisation_admin, scope: :agent)
      visit admin_organisation_agents_path(organisation1)
    end

    it "allows adding an agent in two different organisations" do
      click_link("Ajouter un agent", match: :first)
      fill_in("Email", with: "bob@test.com")
      check(pmi.name)
      click_button("Enregistrer")
      expect(Agent.count).to eq(2)

      visit admin_organisation_agents_path(organisation2)
      click_link("Ajouter un agent", match: :first)
      fill_in("Email", with: "bob@test.com")
      click_button("Enregistrer")
      expect(Agent.count).to eq(2)

      expect(page).to have_content("Agents de ")
      expect(organisation2.reload.agents.count).to eq 2
    end

    describe "invitation email domains" do
      stub_env_with(DEFAULT_DOMAIN_IS_RDV_SOLIDARITES: "true")

      context "when the organisation is using rdv_aide_numerique verticale" do
        let!(:organisation1) { create(:organisation, territory: territory, verticale: :rdv_aide_numerique) }

        it "allows inviting agents on the correct domain" do
          click_link "Ajouter un agent", match: :first
          fill_in "Email", with: "jean@paul.com"
          check(pmi.name)
          click_button "Enregistrer"

          open_email("jean@paul.com")
          expect(current_email.subject).to eq "Vous avez été invité sur RDV Aide Numérique"
          expect(current_email.body).to include "rejoindre RDV Aide Numérique"
        end
      end

      context "when the organisation is using rdv_insertion verticale" do
        let!(:organisation1) { create(:organisation, territory: territory, verticale: :rdv_insertion) }

        it "allows inviting agents on the correct domain" do
          click_link "Ajouter un agent", match: :first
          fill_in "Email", with: "jean@paul.com"
          check(pmi.name)
          click_button "Enregistrer"

          open_email("jean@paul.com")
          expect(current_email.subject).to eq "Vous avez été invité sur RDV Solidarités"
        end
      end
    end

    describe "when the agent already has a pending invitation for this organisation" do
      let!(:invited_agent) do
        create(:agent, :not_confirmed, email: "jean@paul.com", service: pmi, basic_role_in_organisations: [organisation1], invitation_accepted_at: nil)
      end

      before do
        allow(UnblockBrevoTransactionalContact).to receive(:new).and_return(instance_double(UnblockBrevoTransactionalContact, call: true))
      end

      it "proposes to resend the invitation instead of a generic error" do
        click_link "Ajouter un agent", match: :first
        fill_in "Email", with: "jean@paul.com"
        click_button "Enregistrer"

        expect(page).to have_content("Une invitation a déjà été envoyée à jean@paul.com")
        expect(Agent.count).to eq(2)

        click_link "Renvoyer l’invitation"

        expect(page).to have_content("Une nouvelle invitation a été envoyée à l'agent jean@paul.com")
      end
    end

    stub_env_for_proconnect
    specify "CRUD on agents" do
      create(:agent, first_name: "Tony", last_name: "Patrick", email: "tony@patrick.fr", service: pmi, basic_role_in_organisations: [organisation1], invitation_accepted_at: nil)

      visit admin_organisation_agents_path(organisation1)
      expect_page_title("Agents de Organisation n°1")

      click_link "PATRICK Tony"
      expect_page_title("Modifier le niveau de permission de l'agent Tony PATRICK")
      choose "Administrateur"
      click_button("Enregistrer")

      expect_page_title("Agents de Organisation n°1")
      within("table") { expect(page).to have_content("Administrateur", count: 2) }

      click_link "PATRICK Tony"
      click_link("Supprimer le compte")

      expect_page_title("Agents de Organisation n°1")
      expect(page).to have_no_content("Tony PATRICK")

      click_link "Ajouter un agent", match: :first
      fill_in "Email", with: "jean@paul.com"
      check(pmi.name)
      click_button "Enregistrer"

      expect_page_title("Agents de Organisation n°1")
      expect(page).to have_content("jean@paul.com")

      click_on "Se déconnecter"
      open_email("jean@paul.com")
      expect(current_email.subject).to eq "Vous avez été invité sur RDV Service Public"

      current_email.click_link("Accepter l'invitation")

      begin
        click_on "S'identifier avec ProConnect"
      rescue ActionController::RoutingError
        # Capybara essaye de suivre une redirection vers "https://fca.integ01.dev-agentconnect.fr/
        # ce qui n'est pas possible dans l'env de test (il ignore le host et il cherche /authorize dans nos routes).
      end

      expect(page.current_url).to start_with("https://fca.integ01.dev-agentconnect.fr/")
    end
  end

  describe "adding an agent to a new service" do
    let!(:new_service) { create(:service, name: "CSS", territories: []) }

    before do
      create(:agent_territorial_access_right, :territory_admin, agent: organisation_admin, territory: territory)
    end

    it "requires the territory admin to activate the new service", js: true do
      login_as(organisation_admin, scope: :agent)
      visit new_admin_organisation_agent_path(organisation1)
      expect(page).not_to(have_content("CSS"))

      click_link("activer des services supplémentaires")

      find(%(label[for="service-toggle-#{new_service.id}"])).click
      expect(page).to have_content("Service activé")
      click_on("Retour à la création d'agent")

      fill_in "Email", with: "jean@paul.com"
      find(%(label[for="agent_service_ids_#{new_service.id}"])).click
      click_button "Enregistrer"

      expect(Agent.last.services.sole).to eq(new_service)
    end
  end

  describe "editing an agent with multiple services" do
    before do
      login_as(organisation_admin, scope: :agent)
      visit admin_organisation_agents_path(organisation1)
    end

    let!(:other_agent) do
      create(:agent, basic_role_in_organisations: [organisation1], services: [pmi, other_service])
    end

    it "works" do
      visit edit_admin_organisation_agent_path(organisation1, other_agent)
      find("label", text: "Administrateur").click
      click_on "Enregistrer"
      expect(page).to have_content "Agents"
      expect(other_agent.reload.roles.last.access_level).to eq "admin"
    end
  end
end
