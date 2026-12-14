module RdvsContextHelper
  include ActionView::Helpers::DateHelper

  def rdv_context_auto_deletion_notice(territory:)
    "Ce contexte sera supprimé automatiquement #{Territory::RDV_CONTEXT_DELETION_DELAY_LABELS[territory.context_deletion_delay_in_months]}"
  end

  def rdv_context_input_hint(territory)
    "Les informations renseignées ici seront visibles par les agents ayant accès à votre agenda. " \
    "Veuillez limiter les informations sensibles autant que possible. " +
      rdv_context_auto_deletion_notice(territory:)
  end
end
