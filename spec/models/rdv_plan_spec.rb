RSpec.describe RdvPlan do
  describe "#update_user_and_add_to_organisation!" do
    let(:user) { create(:user, email: nil) }
    let(:organisation) { create(:organisation) }
    let(:motif) { create(:motif, organisation:) }
    let(:rdv_plan) { create(:rdv_plan, user:, motif:) }

    it "adds the user to the organisation to make sure they are visible" do
      rdv_plan.update_user_and_add_to_organisation!(email: "francis@factice.org")
      expect(user.reload).to have_attributes(email: "francis@factice.org", organisations: [organisation])
    end
  end

  describe "#build_invitation" do
    let(:organisation) { create(:organisation) }
    let(:motif) { create(:motif, organisation:) }
    let(:lieu) { create(:lieu, organisation:) }
    let(:rdv_plan) { create(:rdv_plan, by_invitation: true, motif:, lieu:) }

    it "construit une invitation pour le motif, le lieu et l'usager du rdv plan" do
      expect(rdv_plan.build_invitation({ sent_via: "sms" }, pro_connect_access_token: nil)).to have_attributes(
        motif:, lieu:, user: rdv_plan.user, inviting_agent: rdv_plan.planning_agent, sent_via: "sms"
      )
    end
  end

  describe "#return_url" do
    let(:application) do
      create(:oauth_application,
             redirect_uri: "http://localhost:4567/omniauth/rdvservicepublic/callback\nhttps://demo.demarches-simplifiees.fr/omniauth/rdvservicepublic/callback")
    end
    let(:user) { create(:user) }
    let(:agent) { create(:agent) }

    it "can only be in a a whitelisted domain name from the corresponding oauth application" do
      rdv_plan = build(:rdv_plan, oauth_application: application)
      rdv_plan.return_url = "nimportequoi.fr/asdf"
      expect(rdv_plan).not_to be_valid

      rdv_plan.return_url = "https://nimportequoi.fr/asdf#test.gouv.fr"
      expect(rdv_plan).not_to be_valid

      rdv_plan.return_url = "http://localhost:4567/beneficiaires/123"
      expect(rdv_plan).to be_valid

      rdv_plan.return_url = "https://demo.demarches-simplifiees.fr/beneficiaires/123"
      expect(rdv_plan).to be_valid
    end

    it "needs to be a http url" do
      rdv_plan = build(:rdv_plan, oauth_application: application, return_url: "javascript:alert(1)")
      expect(rdv_plan).not_to be_valid

      rdv_plan.return_url = "ssh://test.gouv.fr"
      expect(rdv_plan).not_to be_valid
    end
  end
end
