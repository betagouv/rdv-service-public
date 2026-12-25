RSpec.describe Agents::CaldavSyncMailer do
  describe "#sync_disabled_incompatible_server" do
    let(:agent) { create(:agent) }
    let(:mail) { described_class.with(agent:).sync_disabled_incompatible_server }

    it "tells the agent that the sync was deleted because the server is incompatible" do
      expect(mail.to).to eq([agent.email])
      expect(mail.subject).to eq("Votre synchronisation CalDAV a été supprimée")
      expect(mail.body.encoded).to include("pas compatible")
    end
  end

  describe "#config_broken" do
    let(:agent) { create(:agent) }
    let(:mail) { described_class.with(agent:, remote_access_status:).config_broken }

    context "quand le mot de passe n’est plus accepté" do
      let(:remote_access_status) { "unauthorized" }

      it "propose de le mettre à jour" do
        expect(mail.to).to eq([agent.email])
        expect(mail.subject).to eq("Votre synchronisation CalDAV est interrompue")
        expect(mail.body.encoded).to include("Mettre à jour mon mot de passe CalDAV")
      end
    end

    context "quand l’accès au calendrier est refusé" do
      let(:remote_access_status) { "forbidden" }

      it "propose de supprimer la synchronisation" do
        expect(mail.body.encoded).to include("Supprimer ma synchronisation CalDAV")
      end
    end
  end
end
