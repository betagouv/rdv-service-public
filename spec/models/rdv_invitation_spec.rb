RSpec.describe RdvInvitation do
  let(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }
  let(:organisation) { create(:organisation) }

  let(:rdv_invitation) { build(:rdv_invitation, motif:, lieu:, user:, inviting_agent: agent) }

  let(:motif) { create(:motif, organisation:) }
  let(:lieu) { create(:lieu, organisation:) }
  let(:user) { create(:user, organisations: [organisation]) }

  describe "validations" do
    context "when the motif is collectif" do
      let(:motif) { create(:motif, :collectif, organisation:) }

      it "isn't supported" do
        expect(rdv_invitation.tap(&:validate).errors.full_messages).to include("Les invitations ne sont pas encore possible pour les motifs collectifs")
      end
    end

    context "when the motif is ANTS" do
      let(:motif_category) { create(:motif_category, :passeport) }
      let(:motif) { create(:motif, motif_category:, organisation:) }

      it "isn't supported" do
        expect(rdv_invitation.tap(&:validate).errors.full_messages).to include("Les invitations ne sont pas encore possible pour les motifs liés à France Titres")
      end
    end

    context "when the user is a relative" do
      let(:user) { create(:user, :relative, organisations: [organisation]) }

      it "isn't supported" do
        expect(rdv_invitation.tap(&:validate).errors.full_messages).to include("Les invitations ne sont pas encore possible pour les proches.")
      end
    end
  end

  describe "#create_rdv_and_notify" do
    let!(:plage_ouverture) do
      create(:plage_ouverture, :weekdays, motifs: [motif], lieu:, organisation:, first_day: Time.zone.today)
    end

    describe "niveau de notification" do
      context "pour un motif normal" do
        let(:motif) { create(:motif, :visible_and_notified, organisation:) }

        it "crée une participation avec des notifications" do
          rdv_invitation.create_rdv_and_notify(starts_at: plage_ouverture.starts_at)

          expect(rdv_invitation.reload.rdv.participations.first).to have_attributes(
            send_lifecycle_notifications: true,
            send_reminder_notification: true
          )
        end
      end

      context "pour un motif non-notifié" do
        let(:motif) { create(:motif, :visible_and_not_notified, organisation:) }

        it "crée une participation sans notifications" do
          rdv_invitation.create_rdv_and_notify(starts_at: plage_ouverture.starts_at)

          expect(rdv_invitation.reload.rdv.participations.first).to have_attributes(
            send_lifecycle_notifications: false,
            send_reminder_notification: false
          )
        end
      end
    end

    context "quand l'usager supprime son adresse email après l'envoi de l'invitation" do
      let!(:rdv_invitation) { create(:rdv_invitation, motif:, lieu:, user:, inviting_agent: agent) }

      before { user.update!(email: nil) }

      it "rattache quand même le rdv à l'invitation" do
        rdv = rdv_invitation.create_rdv_and_notify(starts_at: plage_ouverture.starts_at)

        expect(rdv_invitation.reload.rdv).to eq(rdv)
      end
    end

    context "when there is a rdv_plan for the invitation" do
      let(:rdv_plan) { create(:rdv_plan, motif:, lieu:, user:) }

      before { rdv_invitation.update!(rdv_plan:) }

      it "updates the rdv on the rdv_plan" do
        rdv_invitation.create_rdv_and_notify(starts_at: 1.week.from_now)
        expect(rdv_plan.reload.rdv).to eq rdv_invitation.rdv
      end
    end

    describe "visio_url_custom" do
      before do
        rdv_invitation.update(visio_url_custom: "https://visio.numerique.gouv.fr/room-xyz")
      end

      it "copies the custom url from the invitation to the rdv" do
        rdv_invitation.create_rdv_and_notify(starts_at: 1.week.from_now)
        expect(Rdv.last.visio_url_custom).to eq "https://visio.numerique.gouv.fr/room-xyz"
      end
    end
  end

  describe "pour une invitation annulée" do
    let(:rdv_invitation) { build(:rdv_invitation, cancelled: true) }

    it "ne permet pas de prendre rendez-vous" do
      expect do
        rdv_invitation.create_rdv_and_notify(starts_at: 1.week.from_now)
      end.not_to change(Rdv, :count)

      expect(rdv_invitation.errors.full_messages).to eq ["Cette invitation a été annulée, il n'est pas possible de prendre ce rendez-vous."]
    end
  end

  describe "#generate_webhook_payload" do
    let(:oauth_application) { create(:oauth_application) }
    let(:other_oauth_application) { create(:oauth_application) }

    before do
      rdv_invitation.save!
      create(:external_reference, item: user, oauth_application:, external_id: "EMPLOIS-1")
      create(:external_reference, item: user, oauth_application: other_oauth_application, external_id: "AUTRE-1")
    end

    it "renvoie le motif, le lieu, l'agent qui invite et l'usager avec sa référence externe pour l'application de l'endpoint" do
      webhook_endpoint = create(:webhook_endpoint, :bypassing_host_validation, organisation:, oauth_application:)

      payload = JSON.parse(rdv_invitation.generate_webhook_payload(:created, event_occurred_at: Time.zone.now, webhook_endpoint:))

      expect(payload["data"]).to include(
        "id" => rdv_invitation.id,
        "motif" => include("id" => motif.id),
        "lieu" => include("id" => lieu.id),
        "inviting_agent" => include("id" => agent.id),
        "user" => { "id" => user.id, "external_id" => "EMPLOIS-1" }
      )
    end

    it "ne renvoie pas de référence externe à un endpoint sans application" do
      webhook_endpoint = create(:webhook_endpoint, :bypassing_host_validation, organisation:)

      payload = JSON.parse(rdv_invitation.generate_webhook_payload(:created, event_occurred_at: Time.zone.now, webhook_endpoint:))

      expect(payload["data"]["user"]).to eq("id" => user.id, "external_id" => nil)
    end
  end
end
