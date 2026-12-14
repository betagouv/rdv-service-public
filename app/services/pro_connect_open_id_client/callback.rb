# voir https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/implementation_technique
module ProConnectOpenIdClient
  class Callback
    class OpenIdFlowError < StandardError; end
    class ApiRequestError < StandardError; end

    def initialize(session_state:, params_state:, callback_url:, nonce:, client_id:, client_secret:)
      @session_state = session_state
      @params_state = params_state
      @callback_url = callback_url
      @nonce = nonce
      @client_id = client_id
      @client_secret = client_secret
    end

    attr_reader :id_token_for_logout, :user_info, :access_token

    def fetch_user_info_from_code!(code)
      validate_state!

      token = fetch_token(code, @callback_url)

      @user_info = fetch_user_info(token)
    rescue StandardError => e
      Sentry.capture_exception(e)
      nil
    end

    def user_email
      @user_info["email"]
    end

    def user_first_name
      # ProConnect renvoie aussi le nom de famille après un espace
      @user_info["given_name"].gsub(/ #{@user_info['usual_name']}$/i, "")
    end

    def user_last_name
      @user_info["usual_name"]
    end

    def user_siret
      @user_info["siret"]
    end

    def user_idp_id
      @user_info["idp_id"]
    end

    def openid_sub
      @user_info["sub"]
    end

    # voir https://partenaires.proconnect.gouv.fr/docs/fournisseur-service/double_authentification
    def went_through_2fa?
      @acr.in?(ProConnectOpenIdClient::Auth::ACR_FOR_2FA)
    end

    private

    def validate_state!
      if @session_state.blank?
        raise OpenIdFlowError, "blank state in session"
      end

      unless ActiveSupport::SecurityUtils.secure_compare(@session_state, @params_state)
        Sentry.add_breadcrumb(Sentry::Breadcrumb.new(
                                message: "ProConnect states",
                                data: {
                                  params: @params_state,
                                  session: @session_state,
                                }
                              ))

        raise OpenIdFlowError, "State in session and params do not match"
      end
    end

    def fetch_token(code, pro_connect_callback_url)
      data = {
        client_id: @client_id,
        client_secret: @client_secret,
        code: code,
        grant_type: "authorization_code",
        redirect_uri: pro_connect_callback_url,
      }

      # Le corps de la requête contient le client_secret, et celui de la réponse les tokens de l'agent :
      # on ne veut pas les retrouver dans les breadcrumbs Sentry.
      request = Typhoeus::Request.new(
        URI("#{ENV['PRO_CONNECT_BASE_URL']}/token").to_s,
        method: :post,
        body: data,
        headers: { "Content-Type" => "application/x-www-form-urlencoded" }
      )
      request.scrub_from_sentry_breadcrumbs = %i[body response_body]
      response = request.run

      handle_response_error(response)

      response_hash = JSON.parse(response.body)

      @id_token_for_logout = response_hash["id_token"]
      @access_token = response_hash["access_token"]
      validate_nonce!(@id_token_for_logout)

      @access_token
    end

    def validate_nonce!(encoded_id_token)
      decoded_id_token = OpenIDConnect::ResponseObject::IdToken.decode(encoded_id_token, pro_connect_config.jwks)

      decoded_id_token.verify!(
        issuer: pro_connect_config.issuer,
        client_id: @client_id,
        nonce: @nonce
      )
      @acr = decoded_id_token.acr
    end

    def fetch_user_info(token)
      uri = URI("#{ENV['PRO_CONNECT_BASE_URL']}/userinfo")
      uri.query = URI.encode_www_form({ schema: "openid" })

      request = Typhoeus::Request.new(uri.to_s, method: :get, headers: { "Authorization" => "Bearer #{token}" })
      request.scrub_from_sentry_breadcrumbs = %i[authorization response_body]
      response = request.run

      handle_response_error(response)

      JWT.decode(response.body, nil, true, algorithms: pro_connect_config.jwks.first["alg"], jwks: pro_connect_config.jwks).first
    end

    def handle_response_error(response)
      unless response.success?
        raise(ApiRequestError, "code:#{response.response_code}, body:#{response.response_body}")
      end
    end

    def pro_connect_config
      Rails.configuration.x.pro_connect_config
    end
  end
end
