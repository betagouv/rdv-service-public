RSpec.describe "Rate limiting on the users side" do
  let(:now) { Time.zone.parse("2026-12-13 8:00") }
  let!(:territory) { create(:territory, departement_number: "92") }
  let!(:organisation) { create(:organisation, territory:) }
  let!(:motif) { create(:motif, organisation:, location_type: "visio") }
  let!(:plage_ouverture) { create(:plage_ouverture, :weekdays, first_day: now, lieu: nil, motifs: [motif], organisation:) }

  before do
    travel_to(now)

    # Write to the cache to pretend that we are one request away from being rate limited
    Rails.cache.write("rate-limit:users/rdv_wizard_steps:127.0.0.1", 29, expires_in: 1.hour.minutes, raw: true)
  end

  it "affiche un message d'erreur si on essaye de prendre trop de rendez-vous" do
    visit public_link_to_motif_path(public_link_id: motif.public_link_id, motif_slug: motif.slug)
    first(:link, "08:00").click

    fill_in("Prénom", with: "Michel")
    fill_in("Nom", with: "Lapin")
    fill_in("Adresse email", with: "michel@lapin.fr")

    click_button("Recevoir un code de connexion")
    fill_in("Code à 6 chiffres", with: LoginCode.most_recent_usable_for(email: "michel@lapin.fr").code)
    click_on("Valider")

    click_button("Confirmer mon RDV")

    expect(page).to have_content("Votre RDV")

    visit public_link_to_motif_path(public_link_id: motif.public_link_id, motif_slug: motif.slug)

    first(:link, "08:00").click
    expect { click_button("Confirmer mon RDV") }.not_to change(Rdv, :count)
    expect(page).to have_content("Trop de rendez-vous ont été pris depuis votre adresse IP dans l'heure écoulée")
  end
end
