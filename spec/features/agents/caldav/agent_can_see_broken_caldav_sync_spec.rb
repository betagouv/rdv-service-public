RSpec.describe "agent avec une synchro CalDAV cassée" do
  let(:agent) { create(:agent, :with_caldav_config) }

  it "voit que la synchronisation est interrompue sur la page de synchronisation d’agenda" do
    agent.caldav_config.update!(remote_access_status: "unauthorized")
    login_as(agent, scope: :agent)

    visit agents_calendar_sync_path

    expect(page).to have_content("Synchronisation interrompue")
    expect(page).not_to have_content("Synchronisation active")
  end
end
