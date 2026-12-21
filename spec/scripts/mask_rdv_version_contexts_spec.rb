# TODO: supprimer après le 01/02/2027

require "rails_helper"

load Rails.root.join("scripts/mask_rdv_version_contexts.rb")

RSpec.describe MaskRdvVersionContexts do
  before { PaperTrail::Version.delete_all }

  it "masque le contexte des versions Rdv dans object et object_changes, sans toucher au reste, et est idempotent" do
    version = PaperTrail::Version.create!(
      item_type: "Rdv", item_id: 1, event: "update",
      object: { "context" => "secret", "autre" => 1 },
      object_changes: { "context" => %w[avant après], "note" => ["x"] }
    )
    version_limites = PaperTrail::Version.create!(
      item_type: "Rdv", item_id: 1, event: "update",
      object: { "context" => nil },
      object_changes: { "context" => [nil, "", "secret"] }
    )
    version_sans_object = PaperTrail::Version.create!(
      item_type: "Rdv", item_id: 1, event: "create",
      object: nil,
      object_changes: { "context" => [nil, "secret"] }
    )
    version_sans_contexte = PaperTrail::Version.create!(
      item_type: "Rdv", item_id: 1, event: "update",
      object: { "note" => "x" }
    )
    version_user = PaperTrail::Version.create!(
      item_type: "User", item_id: 1, event: "update",
      object: { "context" => "secret" }
    )

    described_class.new.run!
    described_class.new.run! # idempotent

    expect(version.reload.object).to eq({ "context" => "[masqué]", "autre" => 1 })
    expect(version.object_changes).to eq({ "context" => ["[masqué]", "[masqué]"], "note" => ["x"] })
    expect(version_limites.reload.object).to eq({ "context" => nil })
    expect(version_limites.object_changes).to eq({ "context" => [nil, "", "[masqué]"] })
    expect(version_sans_object.reload.object).to be_nil
    expect(version_sans_object.object_changes).to eq({ "context" => [nil, "[masqué]"] })
    expect(version_sans_contexte.reload.object).to eq({ "note" => "x" })
    expect(version_user.reload.object).to eq({ "context" => "secret" })
  end
end
