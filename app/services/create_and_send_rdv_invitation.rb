class CreateAndSendRdvInvitation
  include ActiveModel::Validations

  validate :rdv_invitation_is_valid
  validate :user_can_be_notified
  validate :phone_number_present_for_motif_by_phone

  def initialize(rdv_invitation)
    @rdv_invitation = rdv_invitation
  end

  def call
    return false if invalid?

    RdvInvitation.transaction do
      @rdv_invitation.save!
      yield if block_given?
    end

    if @rdv_invitation.sent_via_sms?
      Users::RdvInvitationSms.new_invitation(@rdv_invitation).deliver_later
    else
      Users::RdvInvitationMailer.with(rdv_invitation: @rdv_invitation).new_invitation.deliver_later
    end

    true
  end

  private

  def user
    @rdv_invitation.user
  end

  def rdv_invitation_is_valid
    errors.merge!(@rdv_invitation) if @rdv_invitation.invalid?
  end

  def user_can_be_notified
    if @rdv_invitation.sent_via_sms? && !user.phone_number_mobile?
      errors.add(:base, "#{user.full_name} n'a pas de numéro de mobile, et ne peut donc pas recevoir d'invitation par SMS.")
    elsif @rdv_invitation.sent_via_email? && user.email.blank?
      errors.add(:base, "#{user.full_name} n'a pas d'adresse email, et ne peut donc pas recevoir d'invitation.")
    end
  end

  def phone_number_present_for_motif_by_phone
    if @rdv_invitation.motif.phone? && user.phone_number.blank?
      errors.add(:base, "Le motif est par téléphone mais  le numéro de #{user.full_name} n'est pas renseigné.")
    end
  end
end
