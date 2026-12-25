class AddRemoteAccessStatusToCaldavConfigs < ActiveRecord::Migration[8.1]
  def change
    create_enum :caldav_config_remote_access_status, %w[ok unauthorized forbidden]
    add_column :caldav_configs, :remote_access_status, :enum,
               enum_type: :caldav_config_remote_access_status, default: "ok", null: false,
               comment: "Ce que répond le serveur CalDAV à nos requêtes : ok, unauthorized (401) ou forbidden (403)"
  end
end
