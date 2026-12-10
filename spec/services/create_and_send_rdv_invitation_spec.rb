RSpec.describe CreateAndSendRdvInvitation do
  let(:organisation) { create(:organisation) }
  let(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let(:motif) { create(:motif, organisation:) }

  context "par email" do
    let(:user) { create(:user, email: "francis@factice.org", organisations: [organisation]) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, user:, inviting_agent: agent, sent_via: "email") }

    it "enregistre l'invitation, envoie un email et garde un accusé rattaché à l'invitation" do
      expect(described_class.new(rdv_invitation).call).to be(true)
      perform_enqueued_jobs

      expect(rdv_invitation).to be_persisted
      expect(ActionMailer::Base.deliveries.map(&:to).flatten).to include("francis@factice.org")
      expect(Receipt.last).to have_attributes(
        rdv_invitation:, user:, organisation:, channel: "mail", event: "new_invitation", email_address: "francis@factice.org"
      )
    end

    context "quand l'usager n'a pas d'adresse email" do
      let(:user) { create(:user, email: nil, organisations: [organisation]) }

      it "n'enregistre pas l'invitation et renvoie l'erreur" do
        create_and_send_rdv_invitation = described_class.new(rdv_invitation)

        expect(create_and_send_rdv_invitation.call).to be(false)
        expect(create_and_send_rdv_invitation.errors.full_messages).to eq(["#{user.full_name} n'a pas d'adresse email, et ne peut donc pas recevoir d'invitation."])
        expect(RdvInvitation.count).to eq(0)
      end
    end
  end

  context "par SMS" do
    let(:user) { create(:user, email: nil, phone_number: "0612345678", organisations: [organisation]) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, user:, inviting_agent: agent, sent_via: "sms") }

    before { stub_netsize_ok }

    it "enregistre l'invitation, envoie un SMS et garde un accusé rattaché à l'invitation" do
      expect(described_class.new(rdv_invitation).call).to be(true)
      perform_enqueued_jobs

      expect(rdv_invitation).to be_persisted
      expect(Receipt.last).to have_attributes(
        rdv_invitation:, user:, organisation:, channel: "sms", event: "new_invitation", sms_phone_number: "+33612345678"
      )
    end

    context "quand l'usager n'a pas de numéro de mobile" do
      let(:user) { create(:user, email: nil, phone_number: "0475000000", organisations: [organisation]) }

      it "n'enregistre pas l'invitation et renvoie l'erreur" do
        create_and_send_rdv_invitation = described_class.new(rdv_invitation)

        expect(create_and_send_rdv_invitation.call).to be(false)
        expect(create_and_send_rdv_invitation.errors.full_messages).to eq(["#{user.full_name} n'a pas de numéro de mobile, et ne peut donc pas recevoir d'invitation par SMS."])
        expect(RdvInvitation.count).to eq(0)
      end
    end
  end

  context "quand le motif est par téléphone et que l'usager n'a pas de numéro" do
    let(:motif) { create(:motif, organisation:, location_type: :phone) }
    let(:user) { create(:user, phone_number: nil, organisations: [organisation]) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, user:, inviting_agent: agent, sent_via: "email") }

    it "n'enregistre pas l'invitation et renvoie l'erreur" do
      create_and_send_rdv_invitation = described_class.new(rdv_invitation)

      expect(create_and_send_rdv_invitation.call).to be(false)
      expect(create_and_send_rdv_invitation.errors.full_messages).to eq(["Le motif est par téléphone mais  le numéro de #{user.full_name} n'est pas renseigné."])
      expect(RdvInvitation.count).to eq(0)
    end
  end

  context "quand le bloc lève une exception" do
    let(:user) { create(:user, email: "francis@factice.org", organisations: [organisation]) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, user:, inviting_agent: agent, sent_via: "email") }

    it "n'enregistre pas l'invitation et n'envoie rien" do
      create_and_send_rdv_invitation = described_class.new(rdv_invitation)

      expect do
        expect { create_and_send_rdv_invitation.call { raise ActiveRecord::RecordInvalid } }.to raise_error(ActiveRecord::RecordInvalid)
      end.not_to have_enqueued_mail(Users::RdvInvitationMailer, :new_invitation)
      expect(RdvInvitation.count).to eq(0)
    end
  end

  context "quand l'invitation elle-même n'est pas valide" do
    let(:user) { create(:user, :relative, organisations: [organisation]) }
    let(:rdv_invitation) { build(:rdv_invitation, motif:, user:, inviting_agent: agent, sent_via: "email") }

    it "n'enregistre pas l'invitation et renvoie les erreurs de l'invitation" do
      create_and_send_rdv_invitation = described_class.new(rdv_invitation)

      expect(create_and_send_rdv_invitation.call).to be(false)
      expect(create_and_send_rdv_invitation.errors.full_messages).to include("Les invitations ne sont pas encore possible pour les proches.")
      expect(RdvInvitation.count).to eq(0)
    end
  end
end
