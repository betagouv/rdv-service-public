RSpec.describe FranceConnectV2OpenIdClient::Callback do
  stub_env_with(FRANCECONNECT_V2_BASE_URL: "https://fcp-low.sbx.dev-franceconnect.fr/api/v2")

  let(:callback) do
    described_class.new(
      session_state: "s",
      params_state: "s",
      callback_url: "http://test.host/franceconnect_v2/callback",
      nonce: "n",
      client_id: "fake_france_connect_v2_client_id",
      client_secret: "fake_france_connect_v2_client_secret"
    )
  end

  before do
    FranceConnectV2Stubs.stub_callback_requests("code", { "email" => "francis.factice@exemple.fr" })
  end

  it "n'inclut ni secret ni token dans les breadcrumbs Sentry" do
    breadcrumbs = []
    allow(Sentry).to receive(:add_breadcrumb) { |crumb| breadcrumbs << [crumb.message, crumb.data] }

    expect(callback.fetch_user_info_from_code!("code")).to be_present

    base_url = "https://fcp-low.sbx.dev-franceconnect.fr/api/v2"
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
    expect(breadcrumbs).not_to include("fake_france_connect_v2_client_secret")
    expect(breadcrumbs).not_to include("fake_france_connect_v2_access_token")
    expect(breadcrumbs).not_to include("fake_france_connect_v2_id_token")
    expect(breadcrumbs).not_to include("fake_userinfo_encoded_response_body")
  end
end
