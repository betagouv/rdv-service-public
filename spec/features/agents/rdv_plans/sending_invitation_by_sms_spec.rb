RSpec.describe "Un agent peut envoyer l'invitation à prendre rendez-vous par SMS" do
  let(:rdv_plan) { create(:rdv_plan, user:, rdv_agent: agent, planning_agent: agent) }
  let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
  let!(:motif) { create(:motif, organisation:, location_type: :phone) }
  let!(:user) { create(:user, organisations: [organisation], email: nil, phone_number: "0612345678") }
  let(:organisation) { create(:organisation) }
  let!(:plage_ouverture) { create(:plage_ouverture, :weekdays, agent:, motifs: [motif], first_day: 2.weeks.ago) }

  before do
    agent.enable_feature!("rdv_invitations")
    login_as(agent, scope: :agent)
  end

  it "envoie un SMS et l'indique sur la page de l'invitation" do
    visit agents_rdv_plan_path(rdv_plan.id)
    click_on motif.name
    choose "Inviter #{user.full_name} à choisir un créneau parmi les disponibilités pour ce motif"
    click_on "Continuer"
    click_on "Continuer"

    choose "SMS"
    click_on "Envoyer l'invitation"

    expect(page).to have_content("Un SMS a été envoyé à #{user.full_name} au 0612345678")
    expect_sms_enqueued(phone_number: "+33612345678")

    visit admin_organisation_rdv_invitation_path(organisation, RdvInvitation.last)
    expect(page).to have_content("Un SMS a été envoyé à #{user.full_name}")
  end

  it "refuse l'envoi par SMS sans numéro de mobile et conserve le choix du canal" do
    user.update!(phone_number: "0475000000", email: "francis@factice.org")

    visit agents_rdv_plan_path(rdv_plan.id)
    click_on motif.name
    choose "Inviter #{user.full_name} à choisir un créneau parmi les disponibilités pour ce motif"
    click_on "Continuer"
    click_on "Continuer"

    choose "SMS"
    click_on "Envoyer l'invitation"

    expect(page).to have_content("ne peut donc pas recevoir d'invitation par SMS")
    expect(page).to have_checked_field("SMS")
    expect(RdvInvitation.count).to eq(0)
  end
end
