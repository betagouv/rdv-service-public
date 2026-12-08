class Users::RdvInvitationSms < ApplicationSms
  include Rails.application.routes.url_helpers

  attr_reader :content

  def initialize(rdv_invitation)
    super
    @rdv_invitation = rdv_invitation

    @receipt_params[:user] = rdv_invitation.user
    @receipt_params[:organisation] = rdv_invitation.organisation
  end

  def new_invitation(rdv_invitation)
    url = rdv_invitations_url(rdv_invitation.token, host: domain.host_name).sub(%r{https?://}, "")

    @content = "#{rdv_invitation.organisation.name} vous invite à prendre RDV pour le motif #{rdv_invitation.motif.name}.\nPrendre RDV: #{url}"
  end

  def deliver_later
    SmsJob.perform_later(
      sender_name: domain.sms_sender_name,
      phone_number: @rdv_invitation.user.phone_number_formatted,
      content:,
      territory_id: @rdv_invitation.organisation.territory_id,
      receipt_params: @receipt_params
    )
  end

  private

  def domain
    @rdv_invitation.organisation.domain
  end
end
