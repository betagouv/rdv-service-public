# Toute la connaissance métier sur les réponses 401 d’un serveur CalDAV est regroupée ici.
#
# Le serveur n’accepte plus le mot de passe (changé ou révoqué, compte supprimé, etc.) : la config est cassée.
# L’agent est prévenu par mail et les jobs d’import et d’export sont ignorés
# jusqu’à ce qu’il enregistre des identifiants qui fonctionnent.
module CaldavConfig::UnauthorizedConcern
  extend ActiveSupport::Concern

  included do
    enum :remote_access_status, { ok: "ok", unauthorized: "unauthorized" }, scopes: false, instance_methods: false
  end

  class_methods do
    def unauthorized_error?(error)
      error.is_a?(Calendav::RequestError) && error.response.status.code == 401
    end
  end

  def broken?
    remote_access_status == "unauthorized"
  end

  def flag_as_unauthorized!
    rejected_password = caldav_password

    # Plusieurs jobs peuvent échouer en même temps : le verrou garantit qu’on n’envoie qu’un seul mail.
    # Il recharge aussi la config, que l’agent a pu modifier pendant l’exécution du job.
    with_lock do
      next if broken? || disconnect_in_progress?
      next if caldav_password != rejected_password

      update!(remote_access_status: "unauthorized")
      # Pour que l’import lancé à la réparation ne soit pas ignoré si une synchro a réussi il y a moins d’une minute
      Caldav::ImportAbsencesFromCaldavJob.clear_latest_run_timestamp(agent_id:)
      Agents::CaldavSyncMailer.with(agent:).password_rejected.deliver_later
    end
  end
end
