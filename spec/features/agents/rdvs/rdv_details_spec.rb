RSpec.describe "Agent can see RDV details correctly" do
  before do
    travel_to(Time.zone.local(2022, 4, 4))
    login_as(agent, scope: :agent)
  end

  let(:organisation) { create(:organisation) }
  let(:service) { create(:service) }
  let(:starts_at) { Time.zone.local(2022, 4, 7).at_noon }
  let(:agent) { create(:agent, first_name: "Bruce", last_name: "Wayne", service: service, basic_role_in_organisations: [organisation]) }

  context "Motif is not collective" do
    let(:user) { create(:user, organisations: [organisation]) }
    let(:motif) { create(:motif, name: "Renseignements", organisation:) }
    let(:rdv) { create(:rdv, agents: [agent], users: [user], motif: motif, organisation: organisation, starts_at: starts_at) }
    let!(:receipt) { create(:receipt, rdv: rdv, result: :sent, content: "Vous avez rendez-vous!") }
    let(:prescripteur) { create(:prescripteur, first_name: "Jean", last_name: "Valjean") }

    it "Allows listing RDVs and redirect to show" do
      visit admin_organisation_rdvs_path(organisation)
      expect(page).to have_text("Liste des RDV")
      click_link("Le jeudi 7 avril 2022")
      expect(page).to have_text("Renseignements")
      expect(page).to have_text("Bruce WAYNE")
    end

    describe "users details toggle" do
      before { user.update!(address: "10 rue des Lilas 75001 Paris") }

      it "does not render users details by default" do
        visit admin_organisation_rdvs_path(organisation)
        expect(page).to have_content("Afficher plus de détails usagers")
        expect(page).to have_no_content("Participants")
        expect(page).to have_no_content("10 rue des Lilas")
        expect(page).to have_css(".users-table")
      end

      it "renders users details when show_details=true" do
        visit admin_organisation_rdvs_path(organisation, show_details: true)
        expect(page).to have_field("show-users-details-switch", checked: true)
        expect(page).to have_content("Participants")
        expect(page).to have_content("10 rue des Lilas")
        expect(page).to have_no_css(".users-table")
      end

      it "reloads the page with show_details param when toggled", js: true do
        visit admin_organisation_rdvs_path(organisation)
        find("label[for=show-users-details-switch]").click
        expect(page).to have_content("Participants")
        expect(page).to have_current_path(/show_details=true/)

        find("label[for=show-users-details-switch]").click
        expect(page).to have_no_content("Participants")
        expect(page).to have_no_current_path(/show_details/)
      end
    end

    it "displays the prescripteur when present" do
      rdv.participations.last.update!(created_by: prescripteur)
      visit admin_organisation_rdvs_path(organisation)
      expect(page).to have_content("Prescrit par Jean VALJEAN")
    end

    it "displays the agent prescripteur when present" do
      rdv.participations.last.update!(created_by: agent, created_by_agent_prescripteur: true)
      visit admin_organisation_rdvs_path(organisation)
      expect(page).to have_content("Prescrit par Bruce WAYNE")
    end

    it "Allows showing RDVs data and correctly displays user notifications and notif info" do
      visit admin_organisation_rdv_path(organisation, rdv)
      expect(page).to have_text("Contenu")
      expect(page).to have_text("Vous avez rendez-vous!")
      expect(page).to have_text(user.email)
      expect(page).to have_text(user.phone_number)
    end

    it "show good notification preferences when user has an email" do
      user.update(email: "test@test.fr")
      visit admin_organisation_rdv_path(organisation, rdv)
      expect(page).to have_text(user.email)
      expect(page).not_to have_text(I18n.t("admin.users.notifications_preferences.email_absent"))
    end

    context "The rdv has multiple users" do
      let(:user2) { create(:user, :without_devise_email, :with_no_phone_number, organisations: [organisation]) }

      before do
        create(:participation, user: user2, rdv: rdv)
      end

      it "User_count is correct" do
        expect(rdv.users_count).to eq 2
      end

      it "The second user has no email and no phone number" do
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_text(I18n.t("admin.users.notifications_preferences.sms_absent"))
        expect(page).to have_text(I18n.t("admin.users.notifications_preferences.email_absent"))
      end

      it "User's phone is not mobile" do
        user2.phone_number = "0101010101"
        user2.save
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_text(I18n.t("admin.users.notifications_preferences.sms_invalid"))
      end

      it "User's rdv all notifications are disabled" do
        first_participations = rdv.participations.first
        first_participations.send_lifecycle_notifications = false
        first_participations.send_reminder_notification = false
        first_participations.save
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_text(I18n.t("admin.participations.notifications_summary.none"))
      end

      it "User's rdv lifecycle notifications are disabled" do
        first_participations = rdv.participations.first
        first_participations.send_lifecycle_notifications = false
        first_participations.save
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_text(I18n.t("admin.participations.notifications_summary.lifecycle_off"))
      end

      it "User's rdv reminder notifications are disabled" do
        first_participations = rdv.participations.first
        first_participations.send_reminder_notification = false
        first_participations.save
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_text(I18n.t("admin.participations.notifications_summary.reminder_off"))
      end
    end

    context "when the rdv is over" do
      let(:starts_at) { 1.day.ago }

      it "allows editing the RDV status", js: true do
        visit admin_organisation_rdv_path(organisation, rdv)
        find(".rdv-status-toggle", text: "À renseigner").click
        find("span", text: "Rendez-vous honoré").click
        expect(page).to have_content("Rendez-vous mis à jour")
        expect(rdv.reload.status).to eq("seen")
      end
    end
  end

  context "Motif is collective" do
    let(:user) { create(:user, organisations: [organisation]) }
    let(:user2) { create(:user, organisations: [organisation]) }
    let(:user3) { create(:user, organisations: [organisation]) }
    let(:motif) { create(:motif, :collectif, name: "Atelier Colectif", organisation:) }
    let(:rdv) { create(:rdv, agents: [agent], users: [user, user2, user3], motif: motif, organisation: organisation, starts_at: starts_at, max_participants_count: 3) }
    let!(:receipt) { create(:receipt, rdv: rdv, result: :sent, content: "Vous avez rendez-vous!") }

    it "Rdv is full" do
      visit admin_organisation_rdv_path(organisation, rdv)
      expect(page).not_to have_content("Ajouter un participant")
      expect(page).to have_content("3/3(Complet)")
    end

    it "Rdv is not full" do
      rdv.max_participants_count = 5
      rdv.save
      visit admin_organisation_rdv_path(organisation, rdv)
      expect(page).to have_content("Ajouter un participant")
      expect(page).to have_content("3/5(2 places restantes)")
    end

    it "Rdv has no participants limit" do
      rdv.max_participants_count = nil
      rdv.save
      visit admin_organisation_rdv_path(organisation, rdv)
      expect(page).to have_content("Ajouter un participant")
      expect(page).to have_content("3/X(Pas de limite de places)")
    end
  end

  context "when the rdv is by visio" do
    let(:motif) { create(:motif, location_type: :visio, organisation:) }
    let(:user) { create(:user, organisations: [organisation]) }

    let(:rdv) { create(:rdv, agents: [agent], users: [user], motif: motif, organisation: organisation, starts_at: starts_at, visio_url_custom:) }

    context "quand le lien de visio a été généré" do
      let(:visio_url_custom) { "https://visio.numerique.gouv.fr/abc-defg-hij" }

      it "affiche le lien pour démarrer la visio" do
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_content "Par visioconférence"
        expect(page).to have_link("démarrer la visioconférence", href: "https://visio.numerique.gouv.fr/abc-defg-hij")
      end
    end

    context "quand le lien de visio n'a pas encore été généré" do
      let(:visio_url_custom) { nil }

      it "invite l'agent non connecté via ProConnect à associer son compte pour générer le lien" do
        visit admin_organisation_rdv_path(organisation, rdv)
        expect(page).to have_content "Par visioconférence"
        expect(page).to have_no_link("démarrer la visioconférence")
        expect(page).to have_no_link("Générer le lien de visioconférence")
        expect(page).to have_link("Associer mon compte à ProConnect", href: agents_pro_connect_linking_path)
      end
    end
  end

  specify "affiche le contexte et son délai de suppression automatique" do
    user = create(:user, organisations: [organisation])
    motif = create(:motif, name: "Renseignements", organisation:)
    rdv = create(:rdv, agents: [agent], users: [user], motif:, organisation:, starts_at:, context: "Petites infos perso")

    visit admin_organisation_rdv_path(organisation, rdv)
    expect(page).to have_content("Petites infos perso")
    expect(page).to have_content("Ce contexte sera supprimé automatiquement 3 mois après le RDV")
  end

  specify "affiche la date de suppression quand le contexte a déjà été supprimé automatiquement" do
    user = create(:user, organisations: [organisation])
    motif = create(:motif, name: "Renseignements", organisation:)
    rdv = create(:rdv, agents: [agent], users: [user], motif:, organisation:, starts_at:, context_deleted_at: Time.zone.local(2022, 4, 5))
    visit admin_organisation_rdv_path(organisation, rdv)
    expect(page).to have_content("Le contexte de ce RDV a été supprimé automatiquement le 5 avril 2022")
  end
end
