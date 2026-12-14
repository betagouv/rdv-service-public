RSpec.describe CronJob::DeleteExpiredRdvContexts do
  let(:now) { Time.zone.parse("2026-12-14 10:00") }
  let(:territory) { create(:territory, enable_context_field: true, context_deletion_delay_in_months: 2) }
  let(:organisation) { create(:organisation, territory:) }

  before { travel_to(now) }

  it "supprime le contexte d'un RDV dont le délai de l'espace est dépassé, sans créer de version papertrail" do
    rdv = create(:rdv, organisation: organisation, starts_at: now - 2.months - 1.day, context: "contexte à supprimer")
    expect { described_class.new.perform }.not_to change(PaperTrail::Version, :count)
    rdv.reload
    expect(rdv.context).to be_nil
    expect(rdv.context_deleted_at).to eq(now)
  end

  it "ignore les RDV sans contexte" do
    rdv = create(:rdv, organisation: organisation, starts_at: now - 2.months - 1.day, context: nil)
    described_class.new.perform
    expect(rdv.reload.context_deleted_at).to be_nil
  end

  it "conserve le contexte d'un RDV dont le délai n'est pas encore dépassé" do
    rdv = create(:rdv, organisation: organisation, starts_at: now - 1.month, context: "contexte à conserver")
    described_class.new.perform
    rdv.reload
    expect(rdv.context).to eq("contexte à conserver")
    expect(rdv.context_deleted_at).to be_nil
  end

  it "conserve le contexte quand le champ est désactivé sur l'espace" do
    territory.update!(enable_context_field: false)
    rdv = create(:rdv, organisation: organisation, starts_at: now - 2.months - 1.day, context: "contexte à conserver")
    described_class.new.perform
    expect(rdv.reload.context).to eq("contexte à conserver")
  end

  it "ne re-supprime pas un contexte déjà supprimé" do
    rdv = create(:rdv, organisation: organisation, starts_at: now - 2.months - 1.day, context: "contexte à supprimer")
    described_class.new.perform
    premiere_suppression = rdv.reload.context_deleted_at
    travel_to(now + 1.day) { described_class.new.perform }
    expect(rdv.reload.context_deleted_at).to eq(premiere_suppression)
  end
end
