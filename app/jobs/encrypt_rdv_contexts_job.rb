class EncryptRdvContextsJob < ApplicationJob
  BATCH_SIZE = 1_000

  # Chiffre progressivement les contextes enregistrés en clair avant l'activation de `encrypts :context`.
  # Le job se re-enqueue par batch d'ids croissants tant qu'il reste des contextes à chiffrer.
  def perform(last_id = 0)
    rdvs = Rdv.where.not(context: nil).where("id > ?", last_id).order(:id).limit(BATCH_SIZE)
    rdvs.each do |rdv|
      next if rdv.encrypted_attribute?(:context)

      # update_columns : pas de validation des vieux RDV ni de callbacks (webhooks, paper trail)
      rdv.update_columns(context: rdv.context) # rubocop:disable Rails/SkipsModelValidations
    end
    self.class.perform_later(rdvs.last.id) if rdvs.size == BATCH_SIZE
  end
end
