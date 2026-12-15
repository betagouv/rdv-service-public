class CreateRdvPlanPreferences < ActiveRecord::Migration[8.1]
  def change
    create_table :rdv_plan_preferences do |t|
      t.references :agent, null: false, foreign_key: true, index: false
      t.references :oauth_application, foreign_key: true
      t.boolean :by_invitation, default: false, null: false

      t.timestamps

      t.index %i[agent_id oauth_application_id], unique: true
    end
  end
end
