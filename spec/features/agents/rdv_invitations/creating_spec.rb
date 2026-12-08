RSpec.describe "Agents can send an invitation to a rdv" do
  let(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let(:user) { create(:user, email: nil, organisations: [organisation]) }
  let(:organisation) { create(:organisation) }

  let(:motif) { create(:motif, organisation:) }
  let(:lieu) { create(:lieu, organisation:) }

  let!(:plage_ouverture) do
    create(:plage_ouverture, :weekdays, motifs: [motif], lieu:, organisation:, first_day: 1.week.ago)
  end

  before { login_as agent, scope: :agent }

  context "when the user doesn't have an email address" do
    it "shows an error message" do
      # On devrait sans doute plutôt gérer ce cas lors de la sélection de l'usager, ça fait partie des améliorations à prévoir
      visit new_admin_organisation_rdv_invitation_path(organisation, motif_id: motif.id, user_id: user.id)
      click_on "Envoyer l'invitation"
      expect(page).to have_content "ne peut pas recevoir d'invitation par email"
      expect(RdvInvitation.count).to eq 0
    end
  end

  describe "navigating back to a previous step" do
    it "works" do
      visit new_admin_organisation_rdv_invitation_path(organisation, motif_id: motif.id, user_id: user.id)

      click_on "Retour"
      expect(page).to have_content("Étape 2 sur 3")
    end
  end
end
