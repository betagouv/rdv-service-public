class RemoveAgentsUid < ActiveRecord::Migration[8.1]
  def change
    # C'est safe, on a bien `self.ignored_columns += %w[uid]` dans Agent::CustomDeviseTokenAuthUserOmniauthCallbacks.
    safety_assured do
      remove_column :agents, :uid, :string, default: ""
    end
  end
end
