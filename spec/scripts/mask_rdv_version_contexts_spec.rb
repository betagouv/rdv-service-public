require "rails_helper"

load Rails.root.join("scripts/mask_rdv_version_contexts.rb")

RSpec.describe MaskRdvVersionContexts do
  before { PaperTrail::Version.delete_all }

  def create_version(item_type: "Rdv", item_id: 1, event: "update", object: nil, object_changes: nil)
    PaperTrail::Version.create!(item_type:, item_id:, event:, object:, object_changes:)
  end

  def run_script(start_id = 0)
    expect { described_class.new(start_id).run! }.to output.to_stdout
  end

  it "masque le contexte de object et object_changes en conservant les autres clés" do
    version = create_version(
      object: { "context" => "secret", "autre" => 1 },
      object_changes: { "context" => %w[a b], "note" => ["x"] }
    )

    run_script

    expect(version.reload.object).to eq({ "context" => "[masqué]", "autre" => 1 })
    expect(version.object_changes).to eq({ "context" => ["[masqué]", "[masqué]"], "note" => ["x"] })
  end

  it "masque chaque élément présent du tableau object_changes et conserve nil et chaîne vide" do
    version = create_version(object_changes: { "context" => ["a", nil, ""] })

    run_script

    expect(version.reload.object_changes).to eq({ "context" => ["[masqué]", nil, ""] })
  end

  it "masque object_changes d'une version create dont object est nil" do
    version = create_version(event: "create", object: nil, object_changes: { "context" => [nil, "secret"] })

    run_script

    expect(version.reload.object).to be_nil
    expect(version.object_changes).to eq({ "context" => [nil, "[masqué]"] })
  end

  it "conserve nil et chaîne vide comme valeur de context" do
    version = create_version(object: { "context" => nil }, object_changes: { "context" => [nil, ""] })

    run_script

    expect(version.reload.object).to eq({ "context" => nil })
    expect(version.object_changes).to eq({ "context" => [nil, ""] })
  end

  it "ne touche pas aux versions sans clé context" do
    version = create_version(object: { "note" => "x" }, object_changes: nil)

    run_script

    expect(version.reload.object).to eq({ "note" => "x" })
    expect(version.object_changes).to be_nil
  end

  it "ne touche pas aux versions d'autres item_type" do
    user_version = create_version(item_type: "User", object: { "context" => "secret" })
    agent_version = create_version(item_type: "Agent", object: { "context" => "secret" })

    run_script

    expect(user_version.reload.object).to eq({ "context" => "secret" })
    expect(agent_version.reload.object).to eq({ "context" => "secret" })
  end

  it "loggue uniquement le nombre de versions effectivement masquées" do
    create_version(object: { "context" => "secret" })
    create_version(object_changes: { "context" => %w[a b] })
    create_version(object: { "context" => nil })
    create_version(object: { "note" => "x" })
    create_version(item_type: "User", object: { "context" => "secret" })

    expect { described_class.new.run! }.to output(/2 masquées dans ce batch.*terminé, total masquées = 2/m).to_stdout
  end

  it "ne traite que les versions dont l'id est strictement supérieur au start_id" do
    ancienne = create_version(object: { "context" => "secret" })
    recente = create_version(object: { "context" => "secret" })

    run_script(ancienne.id)

    expect(ancienne.reload.object).to eq({ "context" => "secret" })
    expect(recente.reload.object).to eq({ "context" => "[masqué]" })
  end

  it "est idempotent" do
    version = create_version(object: { "context" => "secret" }, object_changes: { "context" => %w[a b] })

    run_script
    run_script

    expect(version.reload.object).to eq({ "context" => "[masqué]" })
    expect(version.object_changes).to eq({ "context" => ["[masqué]", "[masqué]"] })
  end

  it "continue même si un batch ne contient aucun Rdv" do
    stub_const("MaskRdvVersionContexts::BATCH_SIZE", 2)
    create_version(item_type: "User", object: { "context" => "secret" })
    create_version(item_type: "Agent", object: { "context" => "secret" })
    rdv_version = create_version(object: { "context" => "secret" })

    run_script

    expect(rdv_version.reload.object).to eq({ "context" => "[masqué]" })
  end

  it "supprime la fonction SQL mask_context_jsonb après le run" do
    run_script

    count = ActiveRecord::Base.connection.select_value("SELECT count(*) FROM pg_proc WHERE proname = 'mask_context_jsonb'")
    expect(count).to eq(0)
  end
end
