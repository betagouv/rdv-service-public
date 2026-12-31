RSpec.describe Motif, type: :model do
  let(:motif) { create(:motif, organisation: organisation) }
  let!(:organisation) { create(:organisation, name: "Mon orga") }

  it "have a valid factory" do
    expect(build(:motif)).to be_valid
  end

  it "invalid without #RRGGBB format's color" do
    expect(build(:motif, color: "vert")).to be_invalid
    expect(build(:motif, color: "002233")).to be_invalid
    expect(build(:motif, color: "#002233")).to be_valid
  end

  it "can't be for secretariat and follow up at the same time" do
    expect(build(:motif, for_secretariat: true, follow_up: true)).to be_invalid
  end

  describe "sectorisation for follow-up motifs" do
    it "normalizes agent and organisation sectorisation to department level" do
      [described_class::SECTORISATION_LEVEL_AGENT, described_class::SECTORISATION_LEVEL_ORGANISATION].each do |level|
        motif = build(:motif, follow_up: true, sectorisation_level: level)

        expect { motif.valid? }.to change { motif.sectorisation_level }
          .from(level).to(described_class::SECTORISATION_LEVEL_DEPARTEMENT)
      end
    end

    it "keeps department-level sectorisation for follow-up motifs" do
      motif = build(:motif, follow_up: true, sectorisation_level: described_class::SECTORISATION_LEVEL_DEPARTEMENT)

      expect { motif.valid? }.not_to change { motif.sectorisation_level }
    end

    it "does not change sectorisation for motifs without follow-up" do
      motif = build(:motif, follow_up: false, sectorisation_level: described_class::SECTORISATION_LEVEL_AGENT)

      expect { motif.valid? }.not_to change { motif.sectorisation_level }
    end
  end

  describe "uniqueness" do
    subject { motif.dup }

    let(:service) { build(:service, name: "PMI") }
    let(:motif) { create(:motif, name: "name", location_type: :home, service: service, organisation: organisation) }

    it do
      expect(subject).not_to be_valid
      expect(subject.errors.details).to eq({ base: [{ error: :duplicate_detected }] })
      expect(subject.errors.full_messages.to_sentence).to eq(%(Il existe déjà dans Mon orga un motif À domicile nommé "name" pour le service PMI))
    end

    context "without a service" do
      let(:motif) { create(:motif, name: "name", location_type: :home, service: nil, organisation: organisation) }

      specify do
        expect(subject).not_to be_valid
        expect(subject.errors.details).to eq({ base: [{ error: :duplicate_detected }] })
        expect(subject.errors.full_messages.to_sentence).to eq(%(Il existe déjà dans Mon orga un motif À domicile nommé "name" ouvert à tous les agents))
      end
    end
  end

  describe "#soft_delete" do
    it "doesn't delete the motif with rdvs" do
      now = Time.zone.parse("2020-03-23 15h45")
      travel_to(now)
      motif = create(:motif)
      motif_with_rdv = create(:rdv).motif

      motif_with_rdv.soft_delete
      motif.soft_delete

      expect(described_class.all).to eq [motif_with_rdv]
      expect(motif_with_rdv.reload.deleted_at).to eq(now)
    end
  end

  describe "#archive" do
    it "marks it deleted" do
      motif = create(:motif)
      expect { motif.archive }.to change { motif.reload.deleted_at }.from(nil)
    end

    context "when motif is invalid" do
      it "marks deleted without validating" do
        motif = create(:motif)
        # fait échouer la validation :cant_be_for_secretariat_and_follow_up
        motif.update_columns(for_secretariat: true, follow_up: true) # rubocop:disable Rails/SkipsModelValidations
        expect(motif).to be_invalid
        expect { motif.archive }.to change { motif.reload.deleted_at }.from(nil)
      end
    end
  end

  describe "#destroyable?" do
    it "returns true if motif has rdvs" do
      motif_without_rdv = create(:motif)
      motif_with_rdv = create(:rdv).motif
      expect(motif_without_rdv).to be_destroyable
      expect(motif_with_rdv).not_to be_destroyable
    end
  end

  describe "#destroy!" do
    it "raises an error if motif is not destroyable" do
      motif_with_rdv = create(:rdv).motif
      expect { motif_with_rdv.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError, "Cannot delete record because of dependent rdvs")
    end
  end

  describe "#available_motifs_for_organisation_and_agent" do
    subject { described_class.available_motifs_for_organisation_and_agent(motif.organisation, agent) }

    let(:service) { create(:service) }
    let!(:motif) { create(:motif, service: service, organisation: organisation) }
    let!(:motif2) { create(:motif, service: service, organisation: organisation) }
    let!(:motif3) { create(:motif, :for_secretariat, service: service, organisation: organisation) }
    let!(:motif4) { create(:motif, service: service, organisation: create(:organisation)) }
    let!(:motif5) { create(:motif, service: create(:service), organisation: organisation) }
    let!(:motif_without_service) { create(:motif, service: nil, organisation: organisation) }
    let(:plage_ouverture) { build(:plage_ouverture, agent: agent, organisation: organisation) }

    describe "for agent d'accueil" do
      let(:agent) { create(:agent, agent_accueil_role_in_organisations: [organisation]) }

      it { is_expected.to contain_exactly(motif3, motif_without_service) }

      context "when the agent is also part of another service" do
        before do
          agent.services << service
        end

        it { is_expected.to contain_exactly(motif, motif2, motif3, motif_without_service) }
      end
    end

    describe "for other service" do
      let(:agent) { create(:agent, service: service, basic_role_in_organisations: [organisation]) }

      it { is_expected.to contain_exactly(motif, motif2, motif3, motif_without_service) }
    end

    describe "for admin" do
      let(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }

      it { is_expected.to contain_exactly(motif, motif2, motif3, motif5, motif_without_service) }
    end
  end

  describe "#authorized_agents" do
    subject { motif.authorized_agents.to_a }

    let(:org1) { create(:organisation) }
    let!(:service_pmi) { create(:service, name: "PMI") }
    let!(:agent_pmi1) { create(:agent, basic_role_in_organisations: [org1], service: service_pmi) }
    let!(:agent_pmi2) { create(:agent, basic_role_in_organisations: [org1], service: service_pmi) }
    let!(:intervenant_pmi) { create(:agent, :intervenant, organisations: [org1], service: service_pmi) }
    let!(:agent_autre_service) { create(:agent, basic_role_in_organisations: [org1], service: create(:service, name: "Social")) }
    let!(:motif) { create(:motif, service: service_pmi, organisation: org1) }

    it { is_expected.to contain_exactly(agent_pmi1, agent_pmi2, intervenant_pmi, agent_autre_service) }

    context "agent from same service but different orga" do
      let(:org2) { create(:organisation) }
      let!(:agent_pmi3) { create(:agent, basic_role_in_organisations: [org2], service: service_pmi) }

      it { is_expected.not_to include(agent_pmi3) }
    end

    context "for motif without service" do
      let!(:motif) { create(:motif, service: nil, organisation: org1) }

      it { is_expected.to contain_exactly(agent_pmi1, agent_pmi2, intervenant_pmi, agent_autre_service) }
    end
  end

  describe "for_secretariat?" do
    it "return true if motif for_secretariat" do
      motif = build(:motif, for_secretariat: true, organisation: organisation)
      expect(motif.for_secretariat?).to be true
    end

    it "return false if motif for_secretariat" do
      motif = build(:motif, for_secretariat: false, organisation: organisation)
      expect(motif.for_secretariat?).to be false
    end
  end

  describe "visible_and_notified?" do
    it "vrai quand visible_type == visible_and_notified" do
      motif = build(:motif, :visible_and_notified)
      expect(motif.visible_and_notified?).to be(true)
    end

    it "faux quand visible_type == visible_and_not_notified" do
      motif = build(:motif, :visible_and_not_notified)
      expect(motif.visible_and_notified?).to be(false)
    end

    it "faux quand visible_type == invisible" do
      motif = build(:motif, :invisible)
      expect(motif.visible_and_notified?).to be(false)
    end
  end

  describe "search_by_name_with_location_type" do
    context "some matching motif name + type" do
      subject { described_class.search_by_name_with_location_type(motif.name_with_location_type) }

      let!(:motif) { create(:motif, name: "Rappel PMI", location_type: :phone) }

      it { is_expected.to include(motif) }
    end

    context "no matching motif name" do
      subject { described_class.search_by_name_with_location_type("Rappel PMI-phone") }

      let!(:motif) { create(:motif, name: "Rien a voir", location_type: :phone) }

      it { is_expected.to be_empty }
    end

    context "nil param" do
      subject { described_class.search_by_name_with_location_type(nil) }

      let!(:motif) { create(:motif, name: "Rappel PMI", location_type: :phone) }

      it { is_expected.to be_empty }
    end
  end

  describe "motif de rdv collectif" do
    context "à domicile" do
      let(:motif) { build(:motif, collectif: true, location_type: :home) }

      it "n’est pas valide" do
        expect(motif).not_to be_valid
        expect(motif.errors.full_messages).to eq ["Les RDV collectifs ne peuvent pas être faits par téléphone ou à domicile"]
      end
    end

    context "en visio" do
      let(:motif) { build(:motif, collectif: true, location_type: :visio) }

      it "is valid" do
        expect(motif).to be_valid
      end
    end
  end

  describe "#start_booking_delay" do
    it "return now + 30 minutes when min_public_booking_delay is at default value" do
      now = Time.zone.parse("20220123 14:54")
      travel_to(now)
      motif = build(:motif, min_public_booking_delay: 1800)
      expect(motif.start_booking_delay).to eq(now + 1800.seconds)
    end

    it "return now + 7 days (in minutes) when min_public_booking_delay is set to one week" do
      now = Time.zone.parse("20220123 14:54")
      travel_to(now)
      motif = build(:motif, min_public_booking_delay: 1.week)
      expect(motif.start_booking_delay).to eq(now + 1.week)
    end
  end

  describe "#end_booking_delay" do
    it "return now + 3 months when max_public_booking_delay default value" do
      now = Time.zone.parse("20220123 14:54")
      travel_to(now)
      motif = build(:motif, min_public_booking_delay: 3.months.in_seconds)
      expect(motif.start_booking_delay).to eq(now + 3.months.in_seconds.seconds)
    end
  end

  describe "#booking_delay_range" do
    it "returns (now + min_public_booking_delay)..(now + max_public_booking_delay)" do
      now = Time.zone.parse("20220123 14:54")
      travel_to(now)
      motif = build(:motif, min_public_booking_delay: 30.minutes.in_seconds, max_public_booking_delay: 3.months.in_seconds)
      expect(motif.booking_delay_range).to eq((now + 30.minutes.in_seconds.seconds)..(now + 3.months.in_seconds.seconds))
    end
  end

  describe "#requires_lieu?" do
    it "returns false if the location_type doesn't require a lieu" do
      expect(build(:motif, :by_phone).requires_lieu?).to be(false)
      expect(build(:motif, :at_home).requires_lieu?).to be(false)
    end

    it "returns true if the location_type requires a lieu" do
      expect(build(:motif, :at_public_office).requires_lieu?).to be(true)
    end
  end

  describe "preventing changes once the motif is used in RDVs" do
    context "when motif is not used by any RDV" do
      it "is allowed to change location_type" do
        motif = create(:motif, location_type: "public_office")
        motif.update!(location_type: "phone")
      end

      it "is allowed to change :collectif" do
        motif = create(:motif, collectif: false)
        motif.update!(collectif: true)
      end
    end

    context "when motif is used by any RDV" do
      it "is forbidden from changing location_type" do
        motif = create(:motif, location_type: "public_office", organisation:).tap { create(:rdv, motif: _1, organisation:) }
        motif.update(location_type: "phone")
        expect(motif.errors[:location_type]).to include("ne peut être modifié car le motif est utilisé pour un RDV")
        expect(motif.reload.location_type).to eq("public_office")
      end

      it "is allowed to change :collectif" do
        motif = create(:motif, collectif: false, organisation:).tap { create(:rdv, motif: _1, organisation:) }
        motif.update(collectif: true)
        expect(motif.errors[:collectif]).to include("ne peut être modifié car le motif est utilisé pour un RDV")
        expect(motif.reload.collectif).to be(false)
      end
    end
  end
end
