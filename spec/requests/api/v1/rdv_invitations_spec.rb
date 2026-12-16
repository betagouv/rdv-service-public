RSpec.describe "RDV Invitations API" do
  let!(:oauth_token) do
    create(:access_token, resource_owner_id: agent.id, application:)
  end
  let(:headers) do
    {
      "Content-Type": "application/json",
      Authorization: "Bearer #{oauth_token.plaintext_token}",
    }
  end
  let(:application) { create(:oauth_application) }
  let(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
  let(:organisation) { create(:organisation) }

  describe "#index" do
    let(:motif) { create(:motif, organisation:) }
    let(:lieu) { create(:lieu, organisation:) }
    let(:user) { create(:user) }

    let!(:rdv_invitation) { create(:rdv_invitation, motif:, lieu:, user:, inviting_agent: agent) }
    let!(:other_user_rdv_invitation) { create(:rdv_invitation, motif:, inviting_agent: agent) }

    it "filters by user external_id" do
      create(:external_reference, item: user, oauth_application: application, external_id: "123AB")

      get "/api/v1/rdv_invitations", headers:, params: { user_external_id: "123AB" }, as: :json

      expect(parsed_response_body["rdv_invitations"].pluck("id")).to eq [rdv_invitation.id]
      expect(parsed_response_body["rdv_invitations"].first["user"]).to eq("id" => user.id, "external_id" => "123AB")
    end

    it "does not use the external_id given by another application" do
      create(:external_reference, item: user, oauth_application: create(:oauth_application), external_id: "123AB")

      get "/api/v1/rdv_invitations", headers:, params: { user_external_id: "123AB" }, as: :json

      expect(parsed_response_body["rdv_invitations"]).to be_empty
    end
  end
end
