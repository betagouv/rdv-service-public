RSpec.describe Users::RdvInvitationSms, type: :service do
  describe "#new_invitation" do
    subject { described_class.new_invitation(rdv_invitation).content }

    let(:organisation) { create(:organisation, name: "MDS Valence") }
    let(:motif) { create(:motif, name: "Suivi de dossier", organisation:) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, token: "AB12CD34EF56") }

    it do
      expect(subject).to include("MDS Valence vous invite à prendre RDV pour le motif Suivi de dossier.\nPrendre RDV: www.rdv-solidarites-test.localhost/invit/AB12CD34EF56")
    end
  end
end
