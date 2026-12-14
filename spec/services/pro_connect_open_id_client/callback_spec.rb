RSpec.describe ProConnectOpenIdClient::Callback do
  stub_env_for_proconnect

  let(:callback) do
    described_class.new(
      session_state: "s",
      params_state: "s",
      callback_url: "http://test.host/agent_connect/callback",
      nonce: "n",
      client_id: "ec41582-1d60-4f11-a63b-d8abaece16aa",
      client_secret: "un faux secret de test"
    )
  end

  before do
    ProConnectStubs.stub_callback_requests("code", { "email" => "francis.factice@exemple.fr" })
  end

  it "n'inclut ni secret ni token dans les breadcrumbs Sentry" do
    breadcrumbs = []
    allow(Sentry).to receive(:add_breadcrumb) { |crumb| breadcrumbs << [crumb.message, crumb.data] }

    expect(callback.fetch_user_info_from_code!("code")).to be_present

    base_url = "https://fca.integ01.dev-agentconnect.fr/api/v2"
    scrubbed = "*** scrubbed ***"
    expect(breadcrumbs).to match(
      [
        ["HTTP request", include(url: "#{base_url}/token", body: scrubbed)],
        ["HTTP response", include(code: 200, body: scrubbed)],
        ["HTTP request", include(url: "#{base_url}/userinfo?schema=openid", headers: include("Authorization" => scrubbed))],
        ["HTTP response", include(code: 200, body: scrubbed)],
      ]
    )

    # Filet de sécurité : rien de sensible ailleurs (URL, autres headers, etc.)
    breadcrumbs = breadcrumbs.to_s
    expect(breadcrumbs).not_to include("un faux secret de test")
    expect(breadcrumbs).not_to include("un+faux+secret+de+test")
    expect(breadcrumbs).not_to include("fake proconnect access token")
    expect(breadcrumbs).not_to include("fake proconnect id token")
    expect(breadcrumbs).not_to include("fake_userinfo_encoded_response_body")
  end
end
