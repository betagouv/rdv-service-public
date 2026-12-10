RSpec.describe RdvPlanPreference do
  describe "validations" do
    let(:agent) { create(:agent) }
    let(:oauth_application) { create(:oauth_application) }

    it "n'accepte qu'une préférence par agent et par application" do
      create(:rdv_plan_preference, agent:, oauth_application:)

      expect(build(:rdv_plan_preference, agent:, oauth_application:)).to be_invalid
      expect(build(:rdv_plan_preference, agent:, oauth_application: create(:oauth_application))).to be_valid
      expect(build(:rdv_plan_preference, agent: create(:agent), oauth_application:)).to be_valid
    end

    it "n'accepte qu'une préférence sans application par agent" do
      create(:rdv_plan_preference, agent:, oauth_application: nil)

      expect(build(:rdv_plan_preference, agent:, oauth_application: nil)).to be_invalid
      expect(build(:rdv_plan_preference, agent:, oauth_application:)).to be_valid
    end
  end
end
