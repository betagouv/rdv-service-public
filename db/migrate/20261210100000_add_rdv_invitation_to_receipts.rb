class AddRdvInvitationToReceipts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :receipts, :rdv_invitation, index: { algorithm: :concurrently }
    add_foreign_key :receipts, :rdv_invitations, validate: false
  end
end
