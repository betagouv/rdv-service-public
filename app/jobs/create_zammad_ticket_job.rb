class CreateZammadTicketJob < ApplicationJob
  queue_as :latency_5m

  # Ces erreurs (400, 401, 403, 422) sont a priori définitives : inutile de réessayer
  discard_on Faraday::BadRequestError, Faraday::UnauthorizedError, Faraday::ForbiddenError, Faraday::UnprocessableEntityError

  # Appelé quand le job est abandonné, sur une erreur définitive ou après la 13ème tentative :
  # la demande de support n'arrivera pas dans Zammad.
  after_discard do |_job, error|
    Sentry.capture_message(
      "⚠️ Attention : échec fatal à la création d'un ticket Zammad (job discarded)",
      level: :error,
      fingerprint: ["CreateZammadTicketJobDiscarded"],
      extra: { error: error.inspect }
    )
  end

  def perform(sender_role:, email:, phone_number:, first_name:, last_name:, subject:, body:, tags: [], user_id: nil, agent_id: nil)
    zammad_customer = ZammadCustomer.new(
      email:, rdvsp_role: sender_role, phone: phone_number,
      firstname: first_name, lastname: last_name
    )

    if user_id.present?
      ZammadCustomer::Augmenter.new(zammad_customer).augment_with_user(User.find(user_id))
    elsif agent_id.present?
      ZammadCustomer::Augmenter.new(zammad_customer).augment_with_agent(Agent.find(agent_id))
    else
      ZammadCustomer::Augmenter.new(zammad_customer).run
    end

    created_zammad_customer = ZammadApiClient.upsert_customer(zammad_customer)
    ZammadApiClient.create_ticket(customer_id: created_zammad_customer["id"], sender_role:, subject:, body:, tags:)
  end
end
