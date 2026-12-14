RSpec.describe "Un agent choisit comment organiser le rendez-vous" do
  let(:organisation) { create(:organisation) }
  let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
  let!(:motif) { create(:motif, organisation:, location_type: :phone) }
  let!(:plage_ouverture) { create(:plage_ouverture, :weekdays, agent:, motifs: [motif], first_day: 2.weeks.ago) }
  let!(:user) { create(:user, organisations: [organisation]) }
  let(:oauth_application) { create(:oauth_application) }
  let(:rdv_plan) { create(:rdv_plan, user:, planning_agent: agent, rdv_agent: agent, oauth_application:) }

  before do
    agent.enable_feature!("rdv_invitations")
    login_as(agent, scope: :agent)
  end

  context "sans préférence enregistrée" do
    it "invite l'usager sans enregistrer de préférence" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Comment souhaitez-vous organiser le rendez-vous ?")

      choose "Inviter #{user.full_name} à choisir un créneau parmi les disponibilités pour ce motif"
      click_on "Continuer"

      expect(page).to have_content("Nous allons envoyer une invitation")
      expect(RdvPlanPreference.count).to eq(0)

      click_on "Retour"

      expect(page).to have_content("Comment souhaitez-vous organiser le rendez-vous ?")
    end

    it "enregistre la préférence pour les rendez-vous suivants quand la case est cochée" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      choose "Choisir un horaire maintenant"
      check "Enregistrer ma préférence pour la prochaine prise de rendez-vous"
      click_on "Continuer"

      expect(page).to have_content("cliquez dessus dans l'agenda de l'agent de votre choix")
      expect(RdvPlanPreference.count).to eq(1)
      expect(RdvPlanPreference.last).to have_attributes(agent_id: agent.id, oauth_application_id: oauth_application.id, by_invitation: false)

      visit agents_rdv_plan_path(create(:rdv_plan, user:, planning_agent: agent, rdv_agent: agent, oauth_application:))
      click_on motif.name

      expect(page).to have_content("cliquez dessus dans l'agenda de l'agent de votre choix")

      click_on "Retour"

      expect(page).to have_content("Pour quel motif souhaitez-vous prendre rendez-vous ?")
    end
  end

  context "avec une préférence pour les invitations" do
    before { create(:rdv_plan_preference, agent:, oauth_application:, by_invitation: true) }

    it "passe directement à l'invitation, et efface la préférence si l'agent choisit un horaire" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Nous allons envoyer une invitation")

      click_on "Choisir un horaire"

      expect(page).to have_content("cliquez dessus dans l'agenda de l'agent de votre choix")
      expect(RdvPlanPreference.count).to eq(0)
    end
  end

  context "avec une préférence pour l'agenda" do
    before { create(:rdv_plan_preference, agent:, oauth_application:, by_invitation: false) }

    it "passe directement à l'agenda, et efface la préférence si l'agent envoie une invitation" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Si vous préférez, vous pouvez aussi inviter #{user.full_name} à choisir un créneau parmi les disponibilités pour ce motif.")

      click_on "Envoyer une invitation"

      expect(page).to have_content("Nous allons envoyer une invitation")
      expect(RdvPlanPreference.count).to eq(0)
    end
  end

  context "quand les plages d'ouverture commencent dans deux semaines" do
    let!(:plage_ouverture) { create(:plage_ouverture, :weekdays, agent:, motifs: [motif], first_day: Date.new(2026, 12, 24)) }

    before do
      travel_to(Time.zone.local(2026, 12, 10, 14, 0))
      create(:rdv_plan_preference, agent:, oauth_application:, by_invitation: true)
    end

    it "indique que l'usager pourra choisir un créneau à partir de cette date" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Il y a des créneaux à partir du jeudi 24 décembre pour ce motif.")
      expect(page).to have_button("Continuer")
    end
  end

  context "avec une préférence enregistrée pour une autre application" do
    before { create(:rdv_plan_preference, agent:, oauth_application: create(:oauth_application), by_invitation: true) }

    it "propose le choix" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Comment souhaitez-vous organiser le rendez-vous ?")
    end
  end

  context "quand le motif n'a pas de plage d'ouverture" do
    let!(:plage_ouverture) { nil }

    it "propose de déclarer des disponibilités avant d'inviter" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_field("Déclarer des disponibilités puis inviter #{user.full_name} à choisir un créneau")

      choose "Choisir un horaire maintenant"
      click_on "Continuer"

      expect(page).to have_content("Si vous préférez, vous pouvez aussi déclarer des disponibilités puis inviter #{user.full_name} à choisir un créneau.")
    end

    it "revient à l'invitation depuis le bandeau une fois les plages d'ouverture ajoutées" do
      create(:rdv_plan_preference, agent:, oauth_application:, by_invitation: true)

      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("Il n'y a pas de créneau disponible pour ce motif.")

      click_on "Ajouter des plages d'ouverture"
      create(:plage_ouverture, :weekdays, agent:, motifs: [motif], first_day: 2.weeks.ago)
      click_on "Retourner à la préparation de ce rendez-vous"

      expect(page).to have_content("Nous allons envoyer une invitation")
    end
  end

  context "sans la fonctionnalité d'invitation" do
    before do
      agent.disable_feature!("rdv_invitations")
      create(:rdv_plan_preference, agent:, oauth_application:, by_invitation: true)
    end

    it "passe directement à l'agenda, même avec une préférence pour les invitations" do
      visit agents_rdv_plan_path(rdv_plan)
      click_on motif.name

      expect(page).to have_content("cliquez dessus dans l'agenda de l'agent de votre choix")
      expect(page).to have_no_content("Si vous préférez")
      expect(page).to have_no_link("Envoyer une invitation")
    end
  end
end
