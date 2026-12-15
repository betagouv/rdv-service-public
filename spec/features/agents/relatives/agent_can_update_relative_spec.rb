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
        fill_in "Rechercher un usager par nom, e-mail ou téléphone", with: "nouvelle"
        click_button "Rechercher"
        expect(page).to have_content("NOUVELLE Nadia")
        expect(page).to have_no_content("Nadine")
        choose "NOUVELLE Nadia", allow_label_click: true
        click_button "Changer le responsable"
      end

      expect(page).to have_content("Le responsable de Mimi LEGENDE est maintenant Nadia NOUVELLE")
      expect(relative.reload.responsible).to eq(new_responsible)
    end
  end

  describe "dissocier du responsable" do
    before { visit admin_organisation_user_path(organisation, relative) }

    context "quand le proche n’a aucun moyen de contact" do
      before { relative.update!(email: nil, phone_number: nil) }

      it "demande un e-mail ou un téléphone" do
        visit admin_organisation_user_path(organisation, relative)
        within("#detach-responsible-modal") do
          expect(page).to have_content("Ce proche n'a actuellement aucun moyen de contact")
          click_button "Dissocier du responsable"
        end
        expect(page).to have_content("Veuillez saisir une adresse e-mail ou un numéro de téléphone.")
        expect(relative.reload.responsible).to eq(user)

        within("#detach-responsible-modal") do
          fill_in "Adresse e-mail", with: "mimi@example.com"
          click_button "Dissocier du responsable"
        end
        expect(page).to have_content("Mimi LEGENDE n’est plus rattaché à Fiona LEGENDE")
        expect(relative.reload.responsible).to be_nil
        expect(relative.email).to eq("mimi@example.com")
      end
    end

    context "quand le proche a déjà un moyen de contact" do
      before { relative.update!(email: "mimi@example.com") }

      it "ne demande pas de coordonnées" do
        visit admin_organisation_user_path(organisation, relative)
        within("#detach-responsible-modal") do
          expect(page).to have_no_field("Adresse e-mail")
          click_button "Dissocier du responsable"
        end
        expect(page).to have_content("n’est plus rattaché à Fiona LEGENDE")
        expect(relative.reload.responsible).to be_nil
        expect(relative.email).to eq("mimi@example.com")
      end
    end
  end
end
