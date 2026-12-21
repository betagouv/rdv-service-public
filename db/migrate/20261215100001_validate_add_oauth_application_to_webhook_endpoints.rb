class ValidateAddOauthApplicationToWebhookEndpoints < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :webhook_endpoints, :oauth_applications
  end
end
