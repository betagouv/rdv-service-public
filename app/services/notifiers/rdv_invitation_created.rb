class Notifiers::RdvInvitationCreated < BaseService
  def initialize(rdv_invitation)
    @rdv_invitation = rdv_invitation
  end

  def perform
    if @rdv_invitation.sent_via_sms?
      Users::RdvInvitationSms.new_invitation(@rdv_invitation).deliver_later
    else
      Users::RdvInvitationMailer.with(rdv_invitation: @rdv_invitation).new_invitation.deliver_later
    end
  end
end
