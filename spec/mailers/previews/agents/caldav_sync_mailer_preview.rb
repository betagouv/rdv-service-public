class Agents::CaldavSyncMailerPreview < ActionMailer::Preview
  def sync_disabled_incompatible_server
    agent = Agent.new(email: "francois@factice.cool")
    agent.readonly!

    Agents::CaldavSyncMailer.with(agent:).sync_disabled_incompatible_server
  end

  def config_broken_unauthorized
    config_broken("unauthorized")
  end

  def config_broken_forbidden
    config_broken("forbidden")
  end

  private

  def config_broken(remote_access_status)
    agent = Agent.new(email: "francois@factice.cool")
    agent.readonly!

    Agents::CaldavSyncMailer.with(agent:, remote_access_status:).config_broken
  end
end
