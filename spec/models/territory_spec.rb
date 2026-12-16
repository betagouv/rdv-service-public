RSpec.describe Territory, type: :model do
  it "have a valid factory" do
    expect(build(:territory)).to be_valid
  end

  describe "champ contexte" do
    it "a un délai de suppression du contexte de 3 mois par défaut" do
      expect(create(:territory).context_deletion_delay_in_months).to eq(3)
    end

    it "n'accepte comme délai qu'une valeur de la liste proposée" do
      expect(build(:territory, context_deletion_delay_in_months: 5)).to be_invalid
      expect(build(:territory, context_deletion_delay_in_months: 100)).to be_invalid
      expect(build(:territory, context_deletion_delay_in_months: 24)).to be_valid
    end
  end

  describe "recalcul des comptes sensibles" do
    let(:territory) { create(:territory) }

    it "recalcule les agents de l'espace quand l'obligation de double authentification change" do
      expect { territory.update!(force_2fa_for_agents: true) }.to have_enqueued_job(Territories::RefreshAgentsSensitiveAccountJob).with(territory)
    end

    it "ne recalcule pas les agents quand un autre attribut change" do
      expect { territory.update!(name: "Autre nom") }.not_to have_enqueued_job(Territories::RefreshAgentsSensitiveAccountJob)
    end
  end

  describe "#organisations_agents request don't include duplicates" do
    context "when an agent is attached to 2 organisations" do
      let(:territory) { create(:territory) }
      let(:organisation1) { create(:organisation, territory: territory) }
      let(:organisation2) { create(:organisation, territory: territory) }
      let!(:agent) { create(:agent, basic_role_in_organisations: [organisation1, organisation2]) }

      it { expect(territory.organisations_agents.count).to eq(1) }
    end
  end

  describe "#fill_name_for_departements before_create" do
    subject { territory.reload.name }

    before { territory.save! }

    context "new territory without departement_number" do
      let(:territory) { build(:territory, name: nil, departement_number: "") }

      it { is_expected.to be_nil }
    end

    context "new territory with recognized departement_number" do
      let(:territory) { build(:territory, name: nil, departement_number: "60") }

      it { is_expected.to eq "Oise" }
    end

    context "new territory with name overridden" do
      let(:territory) { build(:territory, name: "LA grande Oise", departement_number: "60") }

      it { is_expected.to eq "LA grande Oise" }
    end

    context "new territory with departement_number not recognized" do
      let(:territory) { build(:territory, name: "", departement_number: "600") }

      it { is_expected.to be_nil }
    end
  end

  describe "#name_in_stats" do
    it "returns name and departement number if exist" do
      territory = build(:territory, departement_number: "93", name: "Seine Saint-Denis")
      expect(territory.name_in_stats).to eq("Seine Saint-Denis - 93")
    end

    it "returns name" do
      territory = build(:territory, departement_number: nil, name: "Seine Saint-Denis")
      expect(territory.name_in_stats).to eq("Seine Saint-Denis")
    end

    it "returns a default value for a territory without any organisations" do
      territory = build(:territory, departement_number: nil, name: nil)
      territory.organisations.delete_all
      expect(territory.name_in_stats).to eq("Espace archivé")
    end
  end

  describe "#waiting_room_enabled?" do
    it "returns false when no notification selected" do
      territory = build(:territory, enable_waiting_room_mail_field: false, enable_waiting_room_color_field: false)
      expect(territory.waiting_room_enabled?).to be(false)
    end

    it "returns true when mail notification selected" do
      territory = build(:territory, enable_waiting_room_mail_field: true, enable_waiting_room_color_field: false)
      expect(territory.waiting_room_enabled?).to be(true)
    end

    it "returns true when agenda rdv color notification selected" do
      territory = build(:territory, enable_waiting_room_mail_field: false, enable_waiting_room_color_field: true)
      expect(territory.waiting_room_enabled?).to be(true)
    end
  end

  describe "special names" do
    let(:visioplainte_territory) do
      create(:territory).tap do |t|
        # Les contraintes de validations sur les noms spéciaux obligent à faire un update_columns ici
        t.update_columns(name: Territory::VISIOPLAINTE_NAME) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    it "doesn't allow changing the name of a territory with a special meaning" do
      expect(visioplainte_territory.update(name: "new name")).to be_falsey
      expect(visioplainte_territory.reload.name).to eq Territory::VISIOPLAINTE_NAME
    end

    it "doesn't allow changing to the name of a territory with a special meaning" do
      normal_territory = create(:territory, name: "Ardennes")

      expect(normal_territory.update(name: Territory::VISIOPLAINTE_NAME)).to be_falsey
      expect(normal_territory.reload.name).to eq "Ardennes"
    end
  end

  describe "#add_ants_motif_categories" do
    let!(:cni_category) { create(:motif_category, name: Api::Ants::EditorController::CNI_MOTIF_CATEGORY_NAME) }
    let!(:passport_category) { create(:motif_category, name: Api::Ants::EditorController::PASSPORT_MOTIF_CATEGORY_NAME) }
    let!(:cni_passport_category) { create(:motif_category, name: Api::Ants::EditorController::CNI_AND_PASSPORT_MOTIF_CATEGORY_NAME) }

    context "quand le territoire n'a aucune catégorie ANTS" do
      it "ajoute les 3 catégories ANTS" do
        territory = create(:territory)
        territory.add_ants_motif_categories
        expect(territory.motif_categories).to contain_exactly(cni_category, passport_category, cni_passport_category)
      end
    end

    context "quand le territoire a déjà certaines catégories ANTS" do
      it "ajoute uniquement les catégories manquantes" do
        territory = create(:territory)
        territory.motif_categories << cni_category
        territory.add_ants_motif_categories
        expect(territory.motif_categories).to contain_exactly(cni_category, passport_category, cni_passport_category)
      end
    end
  end

  # rubocop:disable RSpec/PredicateMatcher
  describe "#any_social_field_enabled?" do
    it "returns true if any social field is enabled" do
      expect(described_class.new.any_social_field_enabled?).to be_falsey
      expect(described_class.new(enable_number_of_children_field: true).any_social_field_enabled?).to be_truthy
    end
  end

  describe "#any_legacy_fields_enabled?" do
    it "returns true if any legacy field is enabled" do
      expect(described_class.new.any_legacy_fields_enabled?).to be_falsey
      expect(described_class.new(enable_address_details: true).any_legacy_fields_enabled?).to be_falsey

      expect(described_class.new(enable_number_of_children_field: true).any_legacy_fields_enabled?).to be_truthy
      expect(described_class.new(enable_notes_field: true).any_legacy_fields_enabled?).to be_truthy
    end
  end
  # rubocop:enable RSpec/PredicateMatcher
end
