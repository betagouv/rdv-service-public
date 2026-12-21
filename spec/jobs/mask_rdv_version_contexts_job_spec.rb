RSpec.describe MaskRdvVersionContextsJob do
  def create_rdv_version(object: nil, object_changes: nil)
    PaperTrail::Version.create!(item_type: "Rdv", item_id: 1, event: "update", object:, object_changes:)
  end

  it "masque le contexte dans object et object_changes, en conservant les autres clés" do
    version = create_rdv_version(
      object: { "context" => "secret", "autre" => 1 },
      object_changes: { "context" => ["a", nil, ""], "note" => ["x"] }
    )

    described_class.perform_now(0)

    version.reload
    expect(version.object).to eq({ "context" => "[masqué]", "autre" => 1 })
    expect(version.object_changes).to eq({ "context" => ["[masqué]", nil, ""], "note" => ["x"] })
  end

  it "conserve nil et la chaîne vide comme valeur de context" do
    version = create_rdv_version(object: { "context" => nil }, object_changes: { "context" => "" })

    described_class.perform_now(0)

    version.reload
    expect(version.object).to eq({ "context" => nil })
    expect(version.object_changes).to eq({ "context" => "" })
  end

  it "ne touche pas aux versions d'un autre item_type" do
    version = PaperTrail::Version.create!(item_type: "User", item_id: 1, event: "update", object: { "context" => "secret" })

    described_class.perform_now(0)

    expect(version.reload.object).to eq({ "context" => "secret" })
  end

  it "ne touche pas aux versions sans clé context" do
    version = create_rdv_version(object: { "note" => "x" }, object_changes: nil)

    described_class.perform_now(0)

    expect(version.reload.object).to eq({ "note" => "x" })
    expect(version.object_changes).to be_nil
  end

  it "est idempotent" do
    version = create_rdv_version(object: { "context" => "secret" })

    described_class.perform_now(0)
    described_class.perform_now(0)

    expect(version.reload.object).to eq({ "context" => "[masqué]" })
  end

  context "avec un start_id" do
    it "ne traite que les versions dont l'id est strictement supérieur au start_id" do
      ancienne = create_rdv_version(object: { "context" => "secret" })
      recente = create_rdv_version(object: { "context" => "secret" })

      described_class.perform_now(ancienne.id)

      expect(ancienne.reload.object).to eq({ "context" => "secret" })
      expect(recente.reload.object).to eq({ "context" => "[masqué]" })
    end
  end

  context "avec plusieurs batchs" do
    it "traite toutes les versions et logge le dernier id de chaque batch" do
      stub_const("MaskRdvVersionContextsJob::BATCH_SIZE", 2)
      versions = 3.times.map { create_rdv_version(object: { "context" => "secret" }) }
      allow(Rails.logger).to receive(:info)

      described_class.perform_now(0)

      expect(versions.map { |v| v.reload.object["context"] }).to all(eq("[masqué]"))
      expect(Rails.logger).to have_received(:info).with(/dernier id = #{versions[1].id}, 2 masquées/)
      expect(Rails.logger).to have_received(:info).with(/dernier id = #{versions[2].id}, 1 masquées/)
      expect(Rails.logger).to have_received(:info).with(/terminé, dernier id = #{versions[2].id}, total masquées = 3/)
    end
  end
end
