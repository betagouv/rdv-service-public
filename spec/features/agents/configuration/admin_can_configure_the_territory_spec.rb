RSpec.describe "Admin can configure the territory" do
  context "with admin agent" do
    it "update territory phone number" do
      territory = create(:territory, name: "Ville de Montreuil")
      organisation = create(:organisation, territory: territory)
      agent = create(:agent, basic_role_in_organisations: [organisation], role_in_territories: [territory])
      login_as(agent, scope: :agent)

      visit edit_admin_territory_path(territory)
      fill_in("Nom", with: "Commune de Montreuil")
      click_on "Enregistrer"
      expect(territory.reload.name).to eq("Commune de Montreuil")
    end
  end

  context "with basic agent" do
    it "forbids from accessing the form" do
      territory = create(:territory, name: "Ville de Montreuil")
      organisation = create(:organisation, territory: territory)
      agent = create(:agent, basic_role_in_organisations: [organisation], role_in_territories: [])
      login_as(agent, scope: :agent)
      visit edit_admin_territory_path(territory)
      expect(page).to have_content("Vous n’avez pas les droits suffisants")
    end
  end

  context "champs de la fiche RDV" do
    let(:territory) { create(:territory, enable_context_field: true) }
    let(:organisation) { create(:organisation, territory:) }
    let(:agent) { create(:agent, basic_role_in_organisations: [organisation], role_in_territories: [territory]) }

    before { login_as(agent, scope: :agent) }

    it "met à jour le délai de suppression automatique du contexte" do
      visit edit_admin_territory_rdv_fields_path(territory)
      select "6 mois après le RDV", from: "Délai de suppression automatique du contexte"
      within(first("form")) { click_on "Enregistrer" }
      expect(territory.reload.context_deletion_delay_in_months).to eq(6)
    end

    it "rejette un délai de suppression hors de la liste proposée" do
      visit edit_admin_territory_rdv_fields_path(territory)
      expect do
        page.driver.submit(:patch, admin_territory_rdv_fields_path(territory), territory: { context_deletion_delay_in_months: 5 })
      end.not_to change { territory.reload.context_deletion_delay_in_months }
    end

    it "masque et désactive le délai de suppression quand le champ contexte est désactivé", js: true do
      visit edit_admin_territory_rdv_fields_path(territory)
      expect(page).to have_selector(:field, "Délai de suppression automatique du contexte", visible: true, disabled: false)

      find("label", text: "Afficher le champ contexte sur les rendez-vous").click
      expect(page).to have_selector(:field, "Délai de suppression automatique du contexte", visible: false, disabled: true)

      find("label", text: "Afficher le champ contexte sur les rendez-vous").click
      expect(page).to have_selector(:field, "Délai de suppression automatique du contexte", visible: true, disabled: false)
    end

    it "conserve le délai enregistré quand on désactive le champ contexte", js: true do
      territory.update!(context_deletion_delay_in_months: 6)
      visit edit_admin_territory_rdv_fields_path(territory)
      find("label", text: "Afficher le champ contexte sur les rendez-vous").click
      within(first("form")) { click_on "Enregistrer" }
      expect(territory.reload.enable_context_field).to be(false)
      expect(territory.context_deletion_delay_in_months).to eq(6)
    end
  end
end
