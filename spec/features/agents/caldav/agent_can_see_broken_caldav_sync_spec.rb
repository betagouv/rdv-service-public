RSpec.describe "statut de la synchro CalDAV" do
  let(:agent) { create(:agent, :with_caldav_config) }

  before { login_as(agent, scope: :agent) }

  # Les deux pages doivent afficher le même statut
  def expect_status_on_both_pages(status)
    [agents_calendar_sync_path, agents_calendar_sync_caldav_sync_path].each do |path|
      visit path
      expect(page).to have_css(".fr-badge", text: status)
    end
  end

  it "est active par défaut" do
    expect_status_on_both_pages("Synchronisation active")
  end

  it "est interrompue quand le mot de passe n’est plus accepté" do
    agent.caldav_config.update!(remote_access_status: "unauthorized")

    expect_status_on_both_pages("Synchronisation interrompue")
  end

  it "est interrompue quand aucune synchro n’a réussi récemment" do
    ExternalCalendarSyncExecution.create!(
      agent:, calendar_url: agent.caldav_config.caldav_agenda_url, successful: true, started_at: 7.hours.ago, ended_at: 7.hours.ago
    )

    expect_status_on_both_pages("Synchronisation interrompue")
  end

  it "est en cours de suppression quand l’agent a supprimé sa configuration" do
    agent.caldav_config.update!(caldav_disconnect_started_at: Time.zone.now)

    expect_status_on_both_pages("Synchronisation en cours de suppression")
  end
end
