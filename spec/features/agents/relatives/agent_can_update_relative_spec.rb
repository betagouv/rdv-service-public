RSpec.describe "Agent can update a relative" do
  let!(:organisation) { create(:organisation, territory: territory) }
  let(:territory) do
    create(:territory, enable_birth_date_field: true)
  end
  let!(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let!(:user) do
    create(:user, first_name: "Fiona", last_name: "LEGENDE", email: "jean@legende.com", organisations: [organisation])
  end

  let!(:relative) do
    create(:user, :relative, responsible: user, first_name: "Mimi", last_name: "LEGENDE")
  end

  before do
    login_as(agent, scope: :agent)
    visit edit_admin_organisation_user_path(organisation, relative)
  end

  it "works" do
    fill_in :user_first_name, with: "Michelle"
    fill_in :user_last_name, with: "Mythe"
    fill_in :user_birth_date, with: "07/11/2001"
    click_button "Enregistrer"
    expect_page_title "Michelle MYTHE"
    expect(page).to have_content("L'usager a été modifié")
    expect(find("#spec-primary-user-card")).to have_content("Informations de votre proche")
    expect(find("#spec-secondary-user-card")).to have_content("Informations sur l'usager responsable")
  end

  describe "changer le responsable", js: true do
    let!(:new_responsible) { create(:user, first_name: "Nadia", last_name: "NOUVELLE", organisations: [organisation]) }
    let!(:other_organisation_user) { create(:user, first_name: "Nadine", last_name: "NOUVELLE-AILLEURS") }

    before { visit admin_organisation_user_path(organisation, relative) }

    it "permet de choisir un autre usager de l’organisation comme responsable" do
      click_button "Changer le responsable"
      within("#change-responsible-modal") do
        expect(page).to have_no_button("Changer le responsable")
        fill_in "Rechercher un usager par nom, e-mail ou téléphone", with: "nouvelle"
        click_button "Rechercher"
        expect(page).to have_content("NOUVELLE Nadia")
        expect(page).to have_button("Changer le responsable")
        expect(page).to have_no_content("Nadine")
        choose "NOUVELLE Nadia", allow_label_click: true
        click_button "Changer le responsable"
      end

      expect(page).to have_content("Le responsable de Mimi LEGENDE est maintenant Nadia NOUVELLE")
      expect(relative.reload.responsible).to eq(new_responsible)
    end
  end
end
