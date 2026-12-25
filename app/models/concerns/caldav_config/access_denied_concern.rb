# Toute la connaissance métier sur les refus d'accès d'un serveur CalDAV (401 et 403) est regroupée ici.
#
# - 401 (unauthorized) : l'authentification échoue (mot de passe changé ou révoqué, compte supprimé, etc).
#   L'agent peut réparer la config en saisissant un nouveau mot de passe.
# - 403 (forbidden) : le compte est authentifié mais n'a pas les droits sur le calendrier.
#   La config n'est pas réparable : il faut la supprimer puis en recréer une.
#
# Dans les deux cas, la config est marquée comme cassée, l'agent est prévenu par mail et on n'enqueue plus de synchro.
# Ces erreurs sont aussi définitives lors de la suppression d'une config : on renonce à nettoyer le calendrier distant.
module CaldavConfig::AccessDeniedConcern
  extend ActiveSupport::Concern

  REMOTE_ACCESS_STATUSES_BY_HTTP_CODE = { 401 => "unauthorized", 403 => "forbidden" }.freeze
  BROKEN_REMOTE_ACCESS_STATUSES = REMOTE_ACCESS_STATUSES_BY_HTTP_CODE.values.freeze

  included do
    enum :remote_access_status, { ok: "ok", unauthorized: "unauthorized", forbidden: "forbidden" }, prefix: :remote_access, scopes: false
  end

  class_methods do
    # Retourne nil si ce code HTTP n'est pas un refus d'accès
    def remote_access_status_for(status_code)
      REMOTE_ACCESS_STATUSES_BY_HTTP_CODE[status_code]
    end

    def access_denied?(error)
      remote_access_status_for(http_status_code(error)).present?
    end

    def access_forbidden?(error)
      remote_access_status_for(http_status_code(error)) == "forbidden"
    end

    # Retourne nil si l'erreur ne vient pas d'une réponse HTTP du serveur CalDAV
    def http_status_code(error)
      error.response.status.code if error.is_a?(Calendav::RequestError)
    end
  end

  def broken?
    remote_access_status.in?(BROKEN_REMOTE_ACCESS_STATUSES)
  end

  def repairable_with_new_password?
    remote_access_unauthorized?
  end

  def flag_as_broken!(status)
    # Plusieurs jobs peuvent échouer en même temps : le verrou garantit qu'on n'envoie qu'un seul mail.
    with_lock do
      next if remote_access_forbidden? || remote_access_status == status.to_s

      update!(remote_access_status: status)
      Agents::CaldavSyncMailer.with(agent:, remote_access_status: status.to_s).config_broken.deliver_later
    end
  end
end
