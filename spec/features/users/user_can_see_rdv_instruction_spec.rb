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
end
