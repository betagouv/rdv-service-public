class AddBrokenReasonToCaldavConfigs < ActiveRecord::Migration[8.1]
  def change
    create_enum :caldav_config_broken_reason, %w[unauthorized forbidden]
    add_column :caldav_configs, :broken_reason, :enum, enum_type: :caldav_config_broken_reason,
                                                       comment: "Renseigné quand le serveur CalDAV refuse nos requêtes : unauthorized (401) ou forbidden (403)"
  end
end
