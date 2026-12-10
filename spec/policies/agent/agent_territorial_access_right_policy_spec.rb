RSpec.describe Agent::AgentTerritorialAccessRightPolicy do
  let(:territory) { create(:territory) }
  let(:target_agent) { create(:agent) }
  let(:agent_territorial_access_right) { create(:agent_territorial_access_right, territory:, agent: target_agent) }

  let(:policy) { described_class.new(current_agent, agent_territorial_access_right) }

  context "when current agent is not admin to this territory" do
    let(:current_agent) { create(:agent) }

    it "returns false" do
      expect(policy.update?).to be false
      expect(policy.allowed_to_make_other_admin?).to be false
      expect(policy.allow_to_manage_access_rights?).to be false
    end
  end

  context "when current agent is not admin and is not allowed to edit access rights" do
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: false, allow_to_manage_access_rights: false) } }

    it "cannot update" do
      expect(policy.update?).to be false
      expect(policy.allowed_to_make_other_admin?).to be false
      expect(policy.allow_to_manage_access_rights?).to be false
    end
  end

  context "when current agent is not admin but is allowed to edit access rights" do
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: false, allow_to_manage_access_rights: true) } }

    it "can update" do
      expect(policy.update?).to be true
      expect(policy.allowed_to_make_other_admin?).to be false
      expect(policy.allow_to_manage_access_rights?).to be true
    end
  end

  context "when current agent is admin but not allowed to edit access rights" do
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: true, allow_to_manage_access_rights: false) } }

    it "can update" do
      expect(policy.update?).to be true
      expect(policy.allowed_to_make_other_admin?).to be true
      expect(policy.allow_to_manage_access_rights?).to be false
    end
  end

  context "when current agent is admin and allowed to edit access rights" do
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: true, allow_to_manage_access_rights: true) } }

    it "can update" do
      expect(policy.update?).to be true
      expect(policy.allowed_to_make_other_admin?).to be true
      expect(policy.allow_to_manage_access_rights?).to be true
    end
  end

  context "when target agent is not in current agent's territories" do
    let(:target_agent) { create(:agent) }
    let(:agent_territorial_access_right) { create(:agent_territorial_access_right, territory: create(:territory), agent: target_agent) }
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: true, allow_to_manage_access_rights: true) } }

    it "cannot update" do
      expect(policy.update?).to be false
      expect(policy.allowed_to_make_other_admin?).to be false
      expect(policy.allow_to_manage_access_rights?).to be false
    end
  end

  context "current_agent is territorial admin and can see the target agent" do
    let(:current_agent) { create(:agent).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: true, allow_to_manage_access_rights: false) } }
    let(:organisation) { create(:organisation, territory: territory) }

    it "allows editing territory_admin, but not the specific access rights" do
      expect(policy.allowed_to_make_other_admin?).to be true
      expect(policy.allow_to_manage_access_rights?).to be false
      expect(policy.update?).to be true
    end
  end

  describe "#permitted_attributes" do
    context "with no rights at all" do
      let(:current_agent) { create(:agent, admin_in_territories: []) }

      it "permits nothing" do
        expect(policy.permitted_attributes).to be_empty
      end
    end

    context "with allow_to_manage_access_rights only" do
      let(:current_agent) { create(:agent) }

      it "permits the 3 specific rights, but not territory_admin" do
        create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_access_rights: true)

        expect(policy.permitted_attributes).to contain_exactly(:allow_to_manage_teams, :allow_to_manage_access_rights, :allow_to_invite_agents)
      end
    end

    context "as territory admin, able to see the target agent" do
      let(:organisation) { create(:organisation, territory: territory) }
      let(:current_agent) { create(:agent, admin_in_territories: [territory]) }
      let(:target_agent) { create(:agent, basic_role_in_organisations: [organisation]) }
      let(:agent_territorial_access_right) { create(:agent_territorial_access_right, agent: target_agent, territory: territory) }

      it "permits territory_admin, but not the 3 specific rights" do
        expect(policy.permitted_attributes).to contain_exactly(:territory_admin)
      end
    end
  end
end
