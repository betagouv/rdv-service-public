class OauthApplication < Doorkeeper::Application
  has_many :rdv_plan_preferences, dependent: :delete_all

  has_paper_trail(only: %w[internal_documentation])

  def self.agent_is_verified_by_an_application?(agent)
    OauthApplication
      .joins(:access_tokens)
      .where(oauth_access_tokens: { resource_owner_id: agent.id })
      .where(grants_autonomous_signup: true)
      .any?
  end

  def domain_names
    redirect_uri.to_s.split.map { |uri| URI.parse(uri).host }
  end
end
