RSpec.describe AgentRemoval, type: :service do
  context "agent belongs to single organisation, with a few absences and plages ouvertures" do
    # orgs must have at least one admin
    let!(:admin_agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:organisation) { create(:organisation) }
    let!(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
    let!(:plage_ouvertures) { create_list(:plage_ouverture, 2, agent: agent, organisation: organisation) }
    let!(:absences) { create_list(:absence, 2, agent: agent) }

    before { create(:webhook_endpoint, :bypassing_host_validation, organisation:, subscriptions: [:agent]) }

    it "succeeds destroy absences and plages ouvertures, and soft delete, but without sending email change confirmation notifications" do
      service = described_class.new(agent, organisation)
      expect(service).to be_valid

      service.remove!

      expect(enqueued_jobs).to be_empty # On n'envoie pas de mails ni de webhooks
      agent.reload
      expect(agent.organisations).to be_empty
      expect(agent.absences).to be_empty
      expect(agent.plage_ouvertures).to be_empty
      expect(agent.deleted_at).not_to be_nil

      # On a une version PaperTrail qui permet de tracer la suppression
      expect(agent.versions.last.event).to eq "update"

      expect(agent.versions.last.object_changes.keys).to eq %w[email deleted_at]
    end

    it "destroys all associations" do
      agent.services = [create(:service)]
      agent.agent_territorial_access_rights = [create(:agent_territorial_access_right, agent:)]
      agent.agent_teams.create!(team: create(:team))
      agent.referent_assignations = [create(:referent_assignation, agent:)]
      agent.sector_attributions = [create(:sector_attribution, :level_agent, agent:)]
      agent.external_calendar_sync_executions = [create(:external_calendar_sync_execution, :with_logs, agent:)]

      service = described_class.new(agent, organisation)
      expect(service).to be_valid

      service.remove!
      agent.reload

      expect(agent.services).to be_empty
      expect(agent.agent_territorial_access_rights).to be_empty
      expect(agent.agent_teams).to be_empty
      expect(agent.referent_assignations).to be_empty
      expect(agent.sector_attributions).to be_empty
      expect(agent.external_calendar_sync_executions).to be_empty
    end
  end

  context "agent belongs to multiple organisations" do
    # orgs must have at least one admin
    let!(:admin_agent) { create(:agent, admin_role_in_organisations: [organisation1, organisation2]) }
    let!(:organisation1) { create(:organisation) }
    let!(:organisation2) { create(:organisation) }
    let!(:agent) { create(:agent, basic_role_in_organisations: [organisation1, organisation2]) }
    let!(:plage_ouvertures1) { create_list(:plage_ouverture, 2, agent: agent, organisation: organisation1) }
    let!(:plage_ouvertures2) { create_list(:plage_ouverture, 2, agent: agent, organisation: organisation2) }
    let!(:absences) { create_list(:absence, 2, agent: agent) }

    it "succeeds and destroy absences and plages ouvertures and not soft delete" do
      expect(agent).not_to receive(:soft_delete)
      service = described_class.new(agent, organisation1)
      expect(service).to be_valid
      service.remove!
      agent.reload
      expect(agent.organisations).to contain_exactly(organisation2)
      expect(agent.plage_ouvertures).to match_array(plage_ouvertures2)
      expect(agent.absences).to match_array(absences)
    end
  end

  context "agent has upcoming RDVs" do
    # orgs must have at least one admin
    let!(:admin_agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:organisation) { create(:organisation) }
    let!(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
    let!(:rdv) { create(:rdv, agents: [agent], organisation: organisation, starts_at: Time.zone.today.next_week(:monday) + 10.hours) }

    it "does not succeed" do
      expect(agent).not_to receive(:soft_delete)
      service = described_class.new(agent, organisation)
      expect(service).to be_invalid
      expect { service.remove! }.to raise_error(StandardError)
      expect(agent.organisations).to include(organisation)
    end
  end

  context "agent has old RDVs" do
    # orgs must have at least one admin
    let!(:admin_agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:organisation) { create(:organisation) }

    it "succeeds" do
      now = Time.zone.parse("2021-02-13 13:00")
      travel_to(now - 2.weeks)
      agent = create(:agent, basic_role_in_organisations: [organisation])
      create(:rdv, agents: [agent], organisation: organisation, starts_at: now.prev_week(:monday) + 10.hours)
      travel_to(now)

      expect(agent).to receive(:soft_delete)
      service = described_class.new(agent, organisation)
      expect(service).to be_valid
      service.remove!
      expect(agent.organisations).to be_empty
    end
  end

  context "l'agent est le seul admin de l'organisation mais il y a d'autres agents basiques" do
    let!(:organisation) { create(:organisation) }
    let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:other_agent) { create(:agent, basic_role_in_organisations: [organisation]) }

    it "raises" do
      expect do
        described_class.new(agent, organisation).remove!
      end.to raise_error(ActiveRecord::RecordNotDestroyed)
    end
  end

  context "l'agent est le seul admin de l'organisation et il n'y a aucun agent basique" do
    let!(:organisation) { create(:organisation) }
    let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }

    it "fonctionne et soft-delete l'agent" do
      described_class.new(agent, organisation).remove!
      expect(organisation.agents).not_to include(agent)
      expect(agent.reload.deleted_at).not_to be_nil
    end
  end

  context "l'agent est admin de l'orga et le seul admin de l'espace" do
    let!(:territory) { create(:territory) }
    let!(:organisation) { create(:organisation, territory:) }
    let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:territorial_role) { create(:agent_territorial_access_right, :territory_admin, agent:, territory:) }

    it "retire l'agent de l'orga mais ne soft-delete pas l'agent, iel conserve son rôle territorial" do
      service = described_class.new(agent, organisation)
      expect(service).to be_valid
      service.remove!
      expect(agent.organisations).not_to include(organisation)
      expect(agent.reload.deleted_at).to be_nil
      expect(agent.admin_territories).to include(territory)
    end
  end

  context "l'agent est admin de l'orga et aussi admin de l'espace (mais pas le seul)" do
    let!(:territory) { create(:territory) }
    let!(:organisation) { create(:organisation, territory:) }
    let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
    let!(:agent1) { create(:agent) }
    let!(:territorial_role) { create(:agent_territorial_access_right, :territory_admin, agent: agent, territory:) }
    let!(:territorial_role1) { create(:agent_territorial_access_right, :territory_admin, agent: agent1, territory:) }

    it "retire l'agent de l'orga mais ne soft-delete pas l'agent, iel conserve son rôle territorial" do
      service = described_class.new(agent, organisation)
      expect(service).to be_valid
      service.remove!
      expect(agent.organisations).not_to include(organisation)
      expect(agent.reload.deleted_at).to be_nil
      expect(agent.admin_territories).to include(territory)
    end
  end

  describe "#should_soft_delete?" do
    subject { described_class.new(agent, organisation1).should_soft_delete? }

    let(:organisation1) { build(:organisation) }

    context "single orga left" do
      let(:agent) { build(:agent, organisations: [organisation1]) }

      it { is_expected.to be true }
    end

    context "no orga left" do
      let(:agent) { build(:agent, organisations: []) }

      it { is_expected.to be true }
    end

    context "multiple orgas left" do
      let(:organisation2) { build(:organisation) }
      let(:agent) { build(:agent, organisations: [organisation1, organisation2]) }

      it { is_expected.to be false }
    end

    context "dernière orga de l'agent mais iel a un rôle territorial" do
      let!(:territory) { create(:territory) }
      let!(:organisation) { create(:organisation, territory:) }
      let!(:agent) { create(:agent, organisations: [organisation]) }
      let!(:territorial_role) { create(:agent_territorial_access_right, :territory_admin, agent: agent, territory:) }

      it "retourne false" do
        expect(described_class.new(agent, organisation).should_soft_delete?).to be false
      end
    end
  end
end
