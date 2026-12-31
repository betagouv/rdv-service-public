RSpec.describe Agents::CaldavSyncMailer do
  describe "#password_rejected" do
    let(:agent) { create(:agent) }
    let(:mail) { described_class.with(agent:).password_rejected }

    it "demande à l’agent de saisir un nouveau mot de passe ou de supprimer sa configuration" do
      expect(mail.to).to eq([agent.email])
      expect(mail.subject).to eq("Votre synchronisation CalDAV est interrompue")
      expect(mail.body.encoded).to include("nouveau mot de passe", "nous ne pourrons pas retirer", "/agents/calendar_sync/caldav_sync")
    end
  end

  describe "#sync_disabled_incompatible_server" do
    let(:agent) { create(:agent) }
    let(:mail) { described_class.with(agent:).sync_disabled_incompatible_server }

    it "tells the agent that the sync was deleted because the server is incompatible" do
      expect(mail.to).to eq([agent.email])
      expect(mail.subject).to eq("Votre synchronisation CalDAV a été supprimée")
      expect(mail.body.encoded).to include("pas compatible")
    end
  end
end
