RSpec.describe "Consignes du RDV pour l’usager" do
  it "affiche les consignes du motif dans un encart en haut de la page du RDV" do
    organisation = create(:organisation)
    motif = create(:motif, instruction_for_rdv: "Pensez à prendre votre carnet de santé", restriction_for_rdv: "Réservé aux personnes éligibles", organisation:)
    rdv = create(:rdv, motif:, organisation:)
    user = rdv.users.first
    login_as(user, scope: :user)
    visit users_rdv_path(rdv)
    within(".fr-callout") do
      expect(page).to have_content("Consignes")
      expect(page).to have_content(motif.instruction_for_rdv)
    end
    expect(page).to have_no_content(motif.restriction_for_rdv)
  end

  it "rend cliquables les liens des consignes avant et après RDV et du message d’annulation", js: true do
    organisation = create(:organisation)
    motif = create(
      :motif,
      organisation:,
      restriction_for_rdv: "Avant : https://example.com/avant",
      instruction_for_rdv: "Après : https://example.com/apres",
      custom_cancel_warning_message: "Annulation : https://example.com/annulation"
    )
    rdv = create(:rdv, motif:, organisation:, starts_at: 5.days.from_now)
    login_as(rdv.users.first, scope: :user)
    visit users_rdv_path(rdv)

    expect(page).to have_link("https://example.com/avant", href: "https://example.com/avant")
    expect(page).to have_link("https://example.com/apres", href: "https://example.com/apres")

    click_on "Annuler le RDV"
    within("#js-cancel-rdv-modal-#{rdv.id}") do
      expect(page).to have_link("https://example.com/annulation", href: "https://example.com/annulation")
    end
  end
end
