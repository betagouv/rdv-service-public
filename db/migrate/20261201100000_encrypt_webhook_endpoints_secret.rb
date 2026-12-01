class EncryptWebhookEndpointsSecret < ActiveRecord::Migration[8.1]
  def up
    WebhookEndpoint.find_each(&:encrypt)

    update_secrets_in_versions do |secret|
      ActiveRecord::Encryption.encryptor.encrypted?(secret) ? secret : secret_type.serialize(secret)
    end
  end

  def down
    WebhookEndpoint.find_each(&:decrypt)

    update_secrets_in_versions { |secret| secret_type.deserialize(secret) }
  end

  private

  def secret_type
    WebhookEndpoint.type_for_attribute(:secret)
  end

  # L'historique PaperTrail contient aussi les secrets, et la page d'admin du webhook les déchiffre pour afficher cet historique
  def update_secrets_in_versions(&)
    PaperTrail::Version.where(item_type: "WebhookEndpoint").find_each do |version|
      object = version.object
      object_changes = version.object_changes
      object["secret"] = yield(object["secret"]) if object&.key?("secret")
      object_changes["secret"] = object_changes["secret"].map(&) if object_changes&.key?("secret")

      version.update_columns(object:, object_changes:)
    end
  end
end
