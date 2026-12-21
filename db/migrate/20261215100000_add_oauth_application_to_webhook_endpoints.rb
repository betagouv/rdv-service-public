class AddOauthApplicationToWebhookEndpoints < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :webhook_endpoints, :oauth_application, index: { algorithm: :concurrently }
    add_foreign_key :webhook_endpoints, :oauth_applications, validate: false
  end
end
