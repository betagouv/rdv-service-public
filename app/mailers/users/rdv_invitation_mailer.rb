class Users::RdvInvitationMailer < ApplicationMailer
  before_action { @rdv_invitation = params[:rdv_invitation] }

  def new_invitation
    subject = "Vous êtes invité.e à prendre rendez-vous"
    mail(subject:, to: @rdv_invitation.user.email)
    save_receipt(subject)
  end

  private

  def save_receipt(subject)
    Receipt.create!(
      user: @rdv_invitation.user, organisation: @rdv_invitation.organisation,
      event: action_name, channel: :mail, result: :processed,
      email_address: @rdv_invitation.user.email, content: subject
    )
  end

  def domain
    @rdv_invitation.organisation.domain
  end
end
