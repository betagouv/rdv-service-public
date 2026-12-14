DEFAULT_TYPHOEUS_TIMEOUT = 15
module Typhoeus
  class Errors::TimeoutError < Errors::TyphoeusError; end

  class Request
    # Liste de symboles indiquant ce qu'il faut masquer dans les breadcrumbs Sentry :
    # - :response_body : le corps de la réponse
    attr_accessor :scrub_from_sentry_breadcrumbs

    def scrub_from_sentry_breadcrumbs?(key)
      scrub_from_sentry_breadcrumbs&.include?(key) || false
    end
  end
end

#
# Typhoeus ne lève pas d'exception en cas de timeout, donc on fait
# en sorte de mettre un timeout par défaut et de lever l'exception.
#
# IMPORTANT : L'usage conventionnel est donc le suivant :
#   si aucun callback `on_failure` n'est défini dans le code de la
#   requête, c'est le `on_failure` ci-dessous qui sera exécuté.
#
Typhoeus.before do |request|
  request.options[:timeout] ||= DEFAULT_TYPHOEUS_TIMEOUT
  if request.on_failure.blank?
    request.on_failure do |response|
      if response.timed_out?
        raise Typhoeus::Errors::TimeoutError, "Timed out calling #{response.request.base_url}"
      end
    end
  end
  true # Petit piège :  si on retourne du falsy, la requête n'est pas exécutée du tout.
end

Typhoeus.before do |request|
  # On n'inclut volontairement ni les headers ni le corps, qui peuvent contenir des données sensibles.
  data = {
    method: request.options[:method],
    url: request.url,
  }
  Sentry.add_breadcrumb Sentry::Breadcrumb.new(message: "HTTP request", data:)
end

Typhoeus.on_complete do |response|
  crumb = Sentry::Breadcrumb.new(
    message: "HTTP response",
    data: {
      code: response.code,
      headers: response.headers.to_h,
      body: response.request&.scrub_from_sentry_breadcrumbs?(:response_body) ? "*** scrubbed ***" : response.body,
      return_code: response.return_code,
    }
  )
  Sentry.add_breadcrumb(crumb)
end
