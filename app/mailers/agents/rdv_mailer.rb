class Agents::RdvMailer < ApplicationMailer
  include DateHelper

  helper DateHelper

  before_action do
    @rdv = params[:rdv]
    @agent = params[:agent]
    @author = params[:author]
    @display_link_to_agent_preferences = true
  end

  default to: -> { @agent.email }

  def rdv_created
    self.ics_payload = @rdv.payload(action: :create, recipient: @agent)
    subject = "Nouveau RDV ajouté pour #{relative_date(@rdv.starts_at)} sur votre agenda #{domain.name}"
    mail(subject: subject)
  end

  def participation_created
    @participation = params[:participation]
    @user = @participation.user
    @rdv = @participation.rdv
    subject = "Nouvelle participation au RDV collectif #{relative_date_with_preposition(@rdv.starts_at)} sur votre agenda #{domain.name}"
    mail(subject: subject)
  end

  def rdv_cancelled(old_starts_at: nil)
    date = old_starts_at || @rdv.starts_at
    self.ics_payload = @rdv.payload(action: :destroy, recipient: @agent)
    subject = "RDV #{relative_date_with_preposition(date)} annulé"
    mail(subject: subject)
  end

  def participation_cancelled
    @participation = params[:participation]
    @user = @participation.user
    @rdv = @participation.rdv
    # L’API permet aussi d’annuler une participation à un RDV individuel.
    self.ics_payload = @rdv.payload(action: :create, recipient: @agent) unless @rdv.collectif?
    subject = "Participation au RDV collectif #{relative_date_with_preposition(@rdv.starts_at)} annulée sur votre agenda #{domain.name}"
    mail(subject: subject)
  end

  def rdv_updated(old_starts_at:, lieu_id:)
    @old_starts_at = old_starts_at
    @address_name = Lieu.find(lieu_id).full_name if lieu_id
    self.ics_payload = @rdv.payload(action: :update, recipient: @agent)
    subject = "RDV #{relative_date_with_preposition(@old_starts_at)} modifié"
    mail(subject: subject)
  end

  # Le RDV est déjà supprimé quand le mail est préparé : on reçoit donc des valeurs simples, pas le RDV lui-même.
  # Les fiches usagers sont référencées par lien pour ne pas faire figurer de données personnelles dans l'email.
  def rdv_destroyed(motif_name:, starts_at:, organisation_id:, user_ids:)
    @motif_name = motif_name
    @starts_at = starts_at
    @organisation_id = organisation_id
    @user_ids = user_ids
    subject = "RDV #{relative_date_with_preposition(@starts_at)} supprimé"
    mail(subject: subject)
  end

  private

  def domain
    @agent.domain
  end
end
