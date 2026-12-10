RSpec.describe "Un agent peut consulter le rendez-vous pris par l'usager depuis une invitation" do
  let(:organisation) { create(:organisation) }
  let!(:agent) { create(:agent, admin_role_in_organisations: [organisation]) }
  let(:motif) { create(:motif, organisation:) }
  let(:lieu) { create(:lieu, organisation:) }
  let(:user) { create(:user, organisations: [organisation]) }
  let!(:plage_ouverture) { create(:plage_ouverture, :weekdays, agent:, motifs: [motif], lieu:, organisation:, first_day: Time.zone.today) }

  let(:rdv_invitation) { create(:rdv_invitation, motif:, lieu:, user:, inviting_agent: agent) }
  let(:rdv_plan) { create(:rdv_plan, user:, motif:, lieu:, planning_agent: agent, by_invitation: true, rdv_invitation:) }

  before do
    rdv_plan
    rdv_invitation.create_rdv_and_notify(starts_at: plage_ouverture.starts_at)
    login_as(agent, scope: :agent)
  end

  it "affiche l'agent du rendez-vous" do
    visit rdv_agents_rdv_plan_path(rdv_plan)

    expect(page).to have_content("Rendez-vous confirmé")
    expect(page).to have_content("Agent : #{agent.full_name}")
  end
end
