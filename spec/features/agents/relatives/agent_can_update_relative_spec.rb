RSpec.describe "Agent can update a proche" do
  let!(:organisation) { create(:organisation, territory: territory) }
  let(:territory) do
    create(:territory, enable_birth_date_field: true)
  end
  let!(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let!(:responsable) do
    create(:user, first_name: "Fiona", last_name: "LEGENDE", email: "jean@legende.com", organisations: [organisation])
  end

  let!(:proche) do
    create(:user, :relative, responsible: responsable, first_name: "Mimi", last_name: "LEGENDE")
  end

  before do
    login_as(agent, scope: :agent)
    visit edit_admin_organisation_user_path(organisation, proche)
  end

  it "works" do
    fill_in :user_first_name, with: "Michelle"
    fill_in :user_last_name, with: "Mythe"
    fill_in :user_birth_date, with: "07/11/2001"
    click_button "Enregistrer"
    expect_page_title "Michelle MYTHE"
    expect(page).to have_content("L'usager a été modifié")
    expect(find("#spec-primary-user-card")).to have_content("Informations de votre proche")
    expect(find("#spec-secondary-user-card")).to have_content("Usager responsable : #{responsable.full_name}")
  end

  describe "changer le responsable", js: true do
    let!(:new_responsible) { create(:user, first_name: "Nadia", last_name: "NOUVELLE", organisations: [organisation]) }
    let!(:other_organisation_user) { create(:user, first_name: "Nadine", last_name: "NOUVELLE-AILLEURS") }

    let!(:other_proche) { create(:user, :relative, responsible: responsable, first_name: "Noa", last_name: "NOUVELLE", organisations: [organisation]) }

    before { visit admin_organisation_user_path(organisation, proche) }

    it "permet de choisir un autre usager de l’organisation comme responsable" do
      click_button "Changer le responsable"
      within("#change-responsible-modal") do
        expect(page).to have_no_button("Changer le responsable")
        fill_in "Rechercher un usager par nom, e-mail ou téléphone", with: "nouvelle"
        click_button "Rechercher"
        expect(page).to have_content("NOUVELLE Nadia")
        expect(page).to have_button("Changer le responsable")
        expect(page).to have_no_content("Nadine")
        expect(page).to have_no_content("Noa")
        choose "NOUVELLE Nadia", allow_label_click: true
        click_button "Changer le responsable"
      end

      expect(page).to have_content("Le responsable de Mimi LEGENDE est maintenant Nadia NOUVELLE")
      expect(proche.reload.responsible).to eq(new_responsible)
    end
  end

  describe "détacher du responsable" do
    before do
      visit admin_organisation_user_path(organisation, proche)
    end

    it "demande au moins un e-mail ou un téléphone puis détache le proche" do
      proche.update!(email: nil, phone_number: nil)
      visit admin_organisation_user_path(organisation, proche)
      within("#detach-responsible-modal") do
        expect(page).to have_content("Ce proche n'a actuellement aucun moyen de contact : les notifications sont envoyées au responsable Fiona LEGENDE")
        expect(page).to have_no_button("Annuler")
        click_button "Détacher ce responsable"
      end
      expect(page).to have_content("Veuillez saisir une adresse e-mail ou un numéro de téléphone.")
      expect(proche.reload.responsible).to eq(responsable)

      within("#detach-responsible-modal") do
        fill_in "Adresse e-mail", with: "mimi@example.com"
        click_button "Détacher ce responsable"
      end
      expect(page).to have_content("Mimi LEGENDE n’est plus rattaché à Fiona LEGENDE")
      expect(proche.reload.responsible).to be_nil
      expect(proche.email).to eq("mimi@example.com")
    end

    it "pré-remplit les champs quand le proche a déjà des coordonnées, et permet de les corriger" do
      proche.update!(email: "mimi@example.com")
      visit admin_organisation_user_path(organisation, proche)

      within("#detach-responsible-modal") do
        expect(page).to have_content("#{proche.full_name} recevra directement les notifications")
        expect(page).to have_field("Adresse e-mail", with: "mimi@example.com")
        fill_in "Adresse e-mail", with: "mimi.corrige@example.com"
        click_button "Détacher ce responsable"
      end

      expect(page).to have_content("Mimi LEGENDE n’est plus rattaché à Fiona LEGENDE")
      expect(proche.reload.responsible).to be_nil
      expect(proche.email).to eq("mimi.corrige@example.com")
    end
  end

  describe "rattacher à un responsable" do
    let!(:usager) { create(:user, first_name: "Sacha", last_name: "SEUL", email: "sacha@example.com", organisations: [organisation]) }

    it "rattache un usager sans responsable à un autre usager", js: true do
      create(:user, first_name: "Nadine", last_name: "LEGENDE-AILLEURS")
      visit admin_organisation_user_path(organisation, usager)

      click_button "Rattacher à un responsable"
      within("#attach-responsible-modal") do
        expect(page).to have_content("non plus à ses propres coordonnées")
        fill_in "Rechercher un usager par nom, e-mail ou téléphone", with: "legende"
        click_button "Rechercher"
        expect(page).to have_content("LEGENDE Fiona")
        expect(page).to have_content("E-mail : jean@legende.com")
        expect(page).to have_no_content("Mimi")
        expect(page).to have_no_content("Nadine")
        choose "LEGENDE Fiona", allow_label_click: true
        click_button "Rattacher à ce responsable"
      end

      expect(page).to have_content("Sacha SEUL est maintenant rattaché à Fiona LEGENDE")
      expect(usager.reload.responsible).to eq(responsable)
      expect(usager.email).to eq("sacha@example.com")
    end

    it "n’est pas proposé pour un usager qui a des proches" do
      visit admin_organisation_user_path(organisation, responsable)

      expect(find("#spec-attach-responsible-card")).to have_content("a des proches et ne peut donc pas être rattaché")
      expect(page).to have_no_button("Rattacher à un responsable")
    end
  end
end
