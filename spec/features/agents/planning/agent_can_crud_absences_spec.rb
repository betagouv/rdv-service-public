RSpec.describe "Agent can CRUD absences" do
  let!(:organisation) { create(:organisation) }
  let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }

  before { login_as(agent, scope: :agent) }

  context "for an agent" do
    let!(:absence) { create(:absence, agent: agent) }

    it "can crud a absence" do
      visit authenticated_agent_root_path
      click_link "Indisponibilités"

      expect(page).to have_link("Créer une indisponibilité") # vue liste
      click_link absence.title

      expect(page).to have_content("Modifier votre indisponibilité")
      fill_in "Description", with: "La belle indisponibilité"
      click_button("Enregistrer")

      expect(page).to have_link("Créer une indisponibilité") # vue liste
      click_link "La belle indisponibilité"

      click_link("Supprimer")
      expect(page).to have_link("Créer une indisponibilité") # vue liste
      expect(page).to have_content("Vous n’avez pas encore créé d’indisponibilité")

      expect { perform_enqueued_jobs }.to change { emails_sent_to(absence.agent.email).size }.by(1)
      open_email(absence.agent.email)
      expect(current_email.subject).to eq("RDV Service Public - Indisponibilité supprimée - La belle indisponibilité")

      click_link "Créer une indisponibilité", match: :first

      expect(page).to have_content("Nouvelle indisponibilité")
      fill_in "Description", with: "Nouvelle indisponibilité"
      fill_in "absence[first_day]", with: Time.zone.today
      fill_in "absence[end_day]", with: Time.zone.today + 2
      click_button "Enregistrer"

      expect { perform_enqueued_jobs }.to change { emails_sent_to(absence.agent.email).size }.by(1)
      open_email(absence.agent.email)
      expect(current_email.subject).to eq("RDV Service Public - Indisponibilité créée - Nouvelle indisponibilité")

      expect(page).to have_link("Créer une indisponibilité") # vue liste
      click_link "Nouvelle indisponibilité"
    end
  end

  context "for an other agent calendar" do
    let!(:service) { create(:service, name: "PMI") }
    let!(:other_agent) { create(:agent, first_name: "Jane", last_name: "FAROU", service: service, basic_role_in_organisations: [organisation]) }
    let!(:absence) { create(:absence, agent: other_agent) }

    it "can crud a absence" do
      visit admin_organisation_planning_absences_path(organisation, agent_id: other_agent.id)
      expect(page).to have_content("Planning deFAROU Jane")
      click_link absence.title

      expect(page).to have_content("Modifier l’indisponibilité de Jane FAROU")
      fill_in "Description", with: "La belle indisponibilité"
      click_button("Enregistrer")

      expect(page).to have_content("Planning deFAROU Jane")
      click_link "La belle indisponibilité"

      click_link("Supprimer")
      expect(page).to have_content("Planning deFAROU Jane")
      expect(page).to have_content("Jane FAROU n’a pas encore créé d’indisponibilité")

      expect { perform_enqueued_jobs }.to change { emails_sent_to(absence.agent.email).size }.by(1)
      open_email(absence.agent.email)
      expect(current_email.subject).to eq("RDV Service Public - Indisponibilité supprimée - La belle indisponibilité")

      click_link "Créer une indisponibilité", match: :first

      expect(page).to have_content("Nouvelle indisponibilité")
      fill_in "Description", with: "Nouvelle indisponibilité"
      fill_in "absence[first_day]", with: Time.zone.today
      fill_in "absence[end_day]", with: Time.zone.today + 2
      click_button "Enregistrer"

      expect { perform_enqueued_jobs }.to change { emails_sent_to(absence.agent.email).size }.by(1)
      open_email(absence.agent.email)
      expect(current_email.subject).to eq("RDV Service Public - Indisponibilité créée - Nouvelle indisponibilité")

      expect(page).to have_content("Planning deFAROU Jane")
      click_link "Nouvelle indisponibilité"
    end
  end

  context "view past absences" do
    let!(:future_absence) { create(:absence, agent: agent) }
    let!(:past_absence) { create(:absence, first_day: Date.new(2019, 7, 4), agent: agent) }

    it do
      visit authenticated_agent_root_path
      click_link "Indisponibilités"
      expect(page).to have_link("Créer une indisponibilité") # vue liste

      click_link "En cours"
      expect(page).to have_content(future_absence.title)
      expect(page).not_to have_content(past_absence.title)

      click_link "Passées"
      expect(page).to have_content(past_absence.title)
      expect(page).not_to have_content(future_absence.title)
    end
  end

  describe "sending an email notification upon deletion" do
    let!(:absence) { create(:absence, agent: agent, start_time: Tod::TimeOfDay.new(8, 30), end_time: Tod::TimeOfDay.new(9, 30)) }

    it "works" do
      visit admin_organisation_planning_absences_path(organisation.id)
      expect { click_link("Supprimer") }.to change(enqueued_jobs, :size).by(1)
      expect { perform_enqueued_jobs }.to change { emails_sent_to(absence.agent.email).size }.by(1)
      open_email(absence.agent.email)
      expect(current_email.subject).to eq("RDV Service Public - Indisponibilité supprimée - #{absence.title}")
      expect(current_email.body).to include(absence.title)
      expect(current_email.body).to include(absence.agent.full_name)
      expect(current_email.body).to include("de 08:30 à 09:30") # on s'assure que les heures sont bien sérialisées et dé-sérialisées (objets Tod::TimeOfDay)
    end
  end

  describe "switching from a multi-day non-recurring absence to a single day weekly absence using the dynamic form" do
    let!(:absence) { create(:absence, :no_recurrence, agent: agent, first_day: Time.zone.today, end_day: 3.days.from_now) }

    it "correctly disables the right field when editing the recurrence type", js: true do
      visit edit_admin_organisation_planning_absence_path(organisation.id, absence.id)
      find("label", text: "Récurrente").click
      find("label", text: "Mardi").click
      click_on "Enregistrer"

      expect(page).to have_content "L'indisponibilité a été modifiée."
      expect(absence.reload.recurrence).to be_present
    end
  end

  describe "switching from a single day weekly absence to a multi-day non-recurring absence using the dynamic form" do
    let!(:absence) { create(:absence, :weekly_on_monday, agent: agent, first_day: Time.zone.today) }

    it "correctly disables the right field when editing the recurrence type", js: true do
      visit edit_admin_organisation_planning_absence_path(organisation.id, absence.id)
      find("label", text: "Ponctuelle").click
      fill_in "absence[end_day]", with: (Time.zone.today + 2).strftime("%d/%m/%Y")

      click_on "Enregistrer"

      expect(page).to have_content "L'indisponibilité a été modifiée."
      expect(absence.reload.recurrence).to be_blank
    end
  end
end
