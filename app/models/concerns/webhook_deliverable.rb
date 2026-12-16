# Hooks into :after_commit (:create and :update) and :around_destroy
# to create jobs for webhooks.
# The receiver must have a corresponding `<class>Blueprint` class.
module WebhookDeliverable
  extend ActiveSupport::Concern

  def generate_webhook_payload(action, event_occurred_at:, webhook_endpoint:)
    meta = {
      model: self.class.name,
      event: action,
      webhook_reason: webhook_reason,
      event_occurred_at:,
      payload_computed_at: Time.zone.now,
      timestamp: event_occurred_at, # champ déprécié
    }
    blueprint_class = "#{self.class.name}Blueprint".constantize
    blueprint_class.render(self, root: :data, meta:, oauth_application_id: webhook_endpoint.oauth_application_id)
  end

  def enqueue_webhook_job(action)
    # NOTE: le payload sera généré dans le job, donc potentiellement désynchronisé
    subscribed_webhook_endpoints.each do |endpoint|
      WebhookJob.perform_later(record: self, action:, webhook_endpoint_id: endpoint.id, event_occurred_at: Time.zone.now)
    end
  end

  def generate_payload_and_send_webhook_for_destroy
    if subscribed_webhook_endpoints.none?
      yield and return
    end

    # Prépare les payloads, avant de supprimer l'objet
    event_occurred_at = Time.zone.now
    payloads = subscribed_webhook_endpoints.to_h do |endpoint|
      [endpoint.id, generate_webhook_payload(:destroyed, event_occurred_at:, webhook_endpoint: endpoint)]
    end

    # Execute la suppression
    yield

    # Envoi les payloads via jobs asynchrones
    payloads.each do |endpoint_id, payload|
      WebhookJob.perform_later(payload, endpoint_id)
    end
  end

  def subscribed_webhook_endpoints
    webhook_endpoints.select { _1.subscriptions.include?(self.class.name.underscore) }
  end

  included do
    # skip_webhooks is used in some cases to explicitly disable webhooks callbacks
    # See: https://stackoverflow.com/a/38998807/2864020
    # webhook_reason is used to give information on the trigger of the webhook (e.g. "rgpd" or "user")
    # See: https://github.com/betagouv/rdv-service-public/pull/3825
    attr_accessor :skip_webhooks, :webhook_reason

    after_commit on: :create, unless: :skip_webhooks do
      enqueue_webhook_job(:created)
    end

    after_commit on: :update, unless: :skip_webhooks do
      enqueue_webhook_job(:updated)
    end

    around_destroy :generate_payload_and_send_webhook_for_destroy, unless: :skip_webhooks
  end
end
