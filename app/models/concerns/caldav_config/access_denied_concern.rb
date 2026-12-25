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

  BROKEN_REASONS_BY_HTTP_STATUS = { 401 => "unauthorized", 403 => "forbidden" }.freeze

  included do
    enum :broken_reason, { unauthorized: "unauthorized", forbidden: "forbidden" }, prefix: :broken

    scope :broken, -> { where.not(broken_reason: nil) }
  end

  class_methods do
    # Retourne nil si ce code HTTP n'est pas un refus d'accès
    def broken_reason_for(status_code)
      BROKEN_REASONS_BY_HTTP_STATUS[status_code]
    end

    def access_denied?(error)
      broken_reason_for(http_status_code(error)).present?
    end

    def access_forbidden?(error)
      broken_reason_for(http_status_code(error)) == "forbidden"
    end

    # Retourne nil si l'erreur ne vient pas d'une réponse HTTP du serveur CalDAV
    def http_status_code(error)
      error.response.status.code if error.is_a?(Calendav::RequestError)
    end
  end

  def broken?
    broken_reason.present?
  end

  def repairable_with_new_password?
    broken_unauthorized?
  end

  # Retourne nil si l'erreur n'est pas un refus d'accès : c'est alors à l'appelant de la traiter.
  def flag_as_broken_if_access_denied!(error)
    reason = self.class.broken_reason_for(self.class.http_status_code(error))
    flag_as_broken!(reason) if reason
    reason
  end

  def flag_as_broken!(reason)
    # Plusieurs jobs peuvent échouer en même temps : le verrou garantit qu'on n'envoie qu'un seul mail.
    with_lock do
      next if broken_forbidden? || broken_reason == reason.to_s

      update!(broken_reason: reason)
      Agents::CaldavSyncMailer.with(agent:, broken_reason: reason.to_s).config_broken.deliver_later
    end
  end
end
