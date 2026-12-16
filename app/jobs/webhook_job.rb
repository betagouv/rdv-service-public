class WebhookJob < ApplicationJob
  class OutgoingWebhookError < StandardError; end

  TIMEOUT = 10

  queue_as :latency_30s
  include ExtendedRetryStrategyConcern

  discard_on(ActiveRecord::RecordNotFound) { |_job, error| Sentry.capture_exception(error) }

  # Pour éviter de fuiter des données personnelles dans les logs
  self.log_arguments = false

  #
  # Deux signatures possibles
  #
  # - perform(payload, webhook_endpoint_id)
  # - perform(record:, action:, webhook_endpoint_id:)
  #
  def perform(*args, **kwargs)
    if kwargs[:record]
      webhook_endpoint = WebhookEndpoint.find(kwargs[:webhook_endpoint_id])

      payload = kwargs[:record].generate_webhook_payload(
        kwargs[:action],
        event_occurred_at: kwargs[:event_occurred_at],
        webhook_endpoint:
      )
    else
      payload, webhook_endpoint_id = args
      webhook_endpoint = WebhookEndpoint.find(webhook_endpoint_id)
    end

    # Les envois de webhooks en env de dev sont notamment utilisés par RDV-I.
    return if Rails.env.development? && webhook_endpoint.target_url !~ /localhost/

    request = Typhoeus::Request.new(
      webhook_endpoint.target_url,
      method: :post,
      headers: {
        "Content-Type" => "application/json; charset=utf-8",
        "X-Lapin-Signature" => OpenSSL::HMAC.hexdigest("SHA256", webhook_endpoint.secret, payload),
      },
      body: payload,
      timeout: TIMEOUT
    )

    request.on_failure do |response|
      # On raise une erreur pour déclencher un retry, mais on ne l'enverra pas à Sentry

      if response.timed_out?
        raise OutgoingWebhookError, "HTTP Timeout, URL: #{webhook_endpoint.target_url}"
      else
        raise OutgoingWebhookError, "HTTP #{response.code}, URL: #{webhook_endpoint.target_url}"
      end
    end

    request.run
  end

  def capture_sentry_warning_for_retry?(exception)
    # On considère que c'est aux systèmes qui reçoivent nos webhooks de surveiller les erreurs qu'ils ont au moment
    # de recevoir nos appels de webhooks.
    # On souhaite donc éviter de notifier sentry pour une erreur lors de l'appel.
    executions == 3 && !exception.is_a?(OutgoingWebhookError)
  end
end
