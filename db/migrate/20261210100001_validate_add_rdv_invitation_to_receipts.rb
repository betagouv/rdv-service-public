class ValidateAddRdvInvitationToReceipts < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :receipts, :rdv_invitations
  end
end
