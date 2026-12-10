class AddSentViaToRdvInvitations < ActiveRecord::Migration[8.1]
  def change
    create_enum :rdv_invitation_sent_via, %w[email sms]
    add_column :rdv_invitations, :sent_via, :enum, enum_type: :rdv_invitation_sent_via, default: "email", null: false
  end
end
