module ProConnectStubs
  extend RSpec::Mocks::ExampleMethods # pour appeler #allow et #receive dans des méthodes de module

  # swd/openid_connect v2 passent par Faraday, qui ne parse le JSON que si le Content-Type l'indique
  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze

  def self.stub_and_run_discover_request
    WebMock.stub_request(:get, "https://fca.integ01.dev-agentconnect.fr/api/v2/.well-known/openid-configuration")
      .to_return(status: 200, body: File.read(Rails.root.join("spec/fixtures/pro_connect/openid-configuration.json").to_s), headers: JSON_HEADERS)
    load Rails.root.join("config/initializers/pro_connect.rb").to_s
  end

  def self.stub_callback_requests(code, user_info, with_2fa: false, host: "http://test.host")
    stub_and_run_discover_request

    if with_2fa
      stub_token_request(code, acr: "eidas0-mfa", host:)
    else
      stub_token_request(code, host:)
    end

    userinfo_encoded_response_body = "fake_userinfo_encoded_response_body"

    stub_userinfo_request(userinfo_encoded_response_body)

    jwks_json = File.read(Rails.root.join("spec/fixtures/pro_connect/jwks.json").to_s)
    WebMock.stub_request(:get, "https://fca.integ01.dev-agentconnect.fr/api/v2/jwks").to_return(status: 200, body: jwks_json, headers: JSON_HEADERS)

    jwks = JSON.parse(jwks_json)

    # En enregistrant puis en rejouant une vrai requête, on a une erreur  JWT::ExpiredSignature: Signature has expired
    # Le plus pragmatique pour cette spec semble donc d'être de stubber le JWT.decode
    allow(JWT).to receive(:decode).with(
      userinfo_encoded_response_body, nil, true,
      algorithms: "ES256",
      jwks: jwks["keys"]
    ).and_return([user_info])
  end

  def self.stub_token_request(code, acr: "eidas1", host: "http://test.host")
    WebMock.stub_request(:post, "https://fca.integ01.dev-agentconnect.fr/api/v2/token").with(
      body: {
        "client_id" => "ec41582-1d60-4f11-a63b-d8abaece16aa",
        "client_secret" => "un faux secret de test",
        "code" => code,
        "grant_type" => "authorization_code",
        "redirect_uri" => "#{host}/agent_connect/callback",
      },
      headers: {
        "Content-Type" => "application/x-www-form-urlencoded",
      }
    ).to_return(status: 200, body: {
      id_token: "fake proconnect id token",
      access_token: "fake proconnect access token",
    }.to_json, headers: {})

    allow(OpenIDConnect::ResponseObject::IdToken).to receive(:decode).and_return(
      instance_double(OpenIDConnect::ResponseObject::IdToken, verify!: true, acr:)
    )
  end

  def self.stub_userinfo_request(response_body)
    WebMock.stub_request(:get, "https://fca.integ01.dev-agentconnect.fr/api/v2/userinfo?schema=openid")
      .with(
        headers: {
          "Authorization" => "Bearer fake proconnect access token",
          "Expect" => "",
          "User-Agent" => "Typhoeus - https://github.com/typhoeus/typhoeus",
        }
      )
      .to_return(status: 200, body: response_body, headers: {})
  end
end
