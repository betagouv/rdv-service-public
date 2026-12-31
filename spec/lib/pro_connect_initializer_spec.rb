RSpec.describe "ProConnect initializer" do # rubocop:disable RSpec/DescribeClass
  stub_env_with(PRO_CONNECT_BASE_URL: "https://fca.integ01.dev-agentconnect.fr/api/v2")

  context "when ProConnect is not accessible" do
    before do
      stub_request(:get, "https://fca.integ01.dev-agentconnect.fr/api/v2/.well-known/openid-configuration")
        .to_return(status: 500, body: "", headers: {})
    end

    it "doesn't raise an error that would keep the application from booting up, but it sends an exception in Sentry" do
      expect { load Rails.root.join("config/initializers/pro_connect.rb").to_s }.not_to(raise_error)
      expect(Rails.configuration.x.pro_connect_unreachable_at_boot_time).to be true

      expect(sentry_events.last.message).to include("ProConnect n'est pas joignable au démarrage de l'application")
    end
  end

  context "when ProConnect is accessible" do
    before do
      stub_request(:get, "https://fca.integ01.dev-agentconnect.fr/api/v2/.well-known/openid-configuration")
        .to_return(status: 200, body: File.read(Rails.root.join("spec/fixtures/pro_connect/openid-configuration.json").to_s), headers: { "Content-Type" => "application/json" })
    end

    it "starts the application normally" do
      load Rails.root.join("config/initializers/pro_connect.rb").to_s
      expect(Rails.configuration.x.pro_connect_unreachable_at_boot_time).to be false
    end
  end
end
