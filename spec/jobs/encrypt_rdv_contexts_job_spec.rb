RSpec.describe EncryptRdvContextsJob, type: :job do
  it "chiffre les contextes enregistrés en clair" do
    rdv = ActiveRecord::Encryption.without_encryption { create(:rdv, context: "contexte en clair") }.reload

    described_class.perform_now

    rdv.reload
    expect(rdv.encrypted_attribute?(:context)).to be(true)
    expect(rdv.context).to eq("contexte en clair")
  end

  it "ne modifie pas les RDV sans contexte" do
    rdv = create(:rdv, context: nil)

    described_class.perform_now

    expect(rdv.reload.context).to be_nil
  end

  it "traite par batch et se re-enqueue s'il reste des contextes à chiffrer" do
    stub_const("EncryptRdvContextsJob::BATCH_SIZE", 2)
    rdvs = Array.new(3) { ActiveRecord::Encryption.without_encryption { create(:rdv, context: "contexte en clair") }.reload }

    expect { described_class.perform_now }.to have_enqueued_job(described_class)

    expect(rdvs.first(2).map { it.reload.encrypted_attribute?(:context) }).to all(be(true))
    expect(rdvs.last.reload.encrypted_attribute?(:context)).to be(false)
  end
end
