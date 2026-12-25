class AddBrokenToCaldavConfigs < ActiveRecord::Migration[8.1]
  def change
    add_column :caldav_configs, :broken, :boolean, null: false, default: false
  end
end
