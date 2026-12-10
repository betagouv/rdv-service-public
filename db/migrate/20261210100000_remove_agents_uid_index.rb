# Première étape de la suppression de agents.uid, qui est devenu un alias de email.
# La colonne n'est plus écrite par l'application : les nouveaux agents prennent la valeur par défaut "",
# ce qui violerait cet index unique. L'unicité reste garantie par index_agents_on_email.
class RemoveAgentsUidIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :agents, name: "index_agents_on_uid_and_provider", algorithm: :concurrently
  end

  def down
    safety_assured { execute "UPDATE agents SET uid = email" }
    add_index :agents, %i[uid provider], unique: true, where: "(uid IS NOT NULL)",
                                         name: "index_agents_on_uid_and_provider", algorithm: :concurrently
  end
end
