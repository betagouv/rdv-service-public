class EnqueueEncryptRdvContextsJob < ActiveRecord::Migration[8.1]
  def up
    EncryptRdvContextsJob.perform_later
  end

  def down
    # le job est idempotent, rien à annuler
  end
end
