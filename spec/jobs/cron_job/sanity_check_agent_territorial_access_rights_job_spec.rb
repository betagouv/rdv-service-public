RSpec.describe CronJob::SanityCheckAgentTerritorialAccessRightsJob, type: :job do
  describe "#perform" do
    it "recrée les droits territoriaux manquants et alerte sur Sentry" do
      organisation = create(:organisation)
      agent = create(:agent, organisations: [organisation])
      agent.agent_territorial_access_rights.destroy_all # simule une donnée incohérente
      allow(Sentry).to receive(:capture_message)
      described_class.perform_now
      expect(agent.reload.agent_territorial_access_rights.where(territory: organisation.territory)).to exist
      expect(Sentry).to have_received(:capture_message)
    end

    it "ne fait rien quand tous les agents ont un droit sur le territoire de leurs organisations" do
      organisation = create(:organisation)
      agent = create(:agent, organisations: [organisation])
      create(:agent_territorial_access_right, agent: agent, territory: organisation.territory)
      allow(Sentry).to receive(:capture_message)
      described_class.perform_now
      expect(Sentry).not_to have_received(:capture_message)
    end
  end
end
