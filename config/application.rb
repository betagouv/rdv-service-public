require_relative "boot"

# Selectively load modules instead of requiring rails/all
# require "rails/all"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "action_mailer/railtie"
require "active_job/railtie"
require "action_cable/engine"

require "dsfr/assets"
require "dsfr/components"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# Skylight ne doit s'activer que sur les serveurs web (conteneurs Scalingo "web-1", "web-2"…), pas en console, dans les jobs ou les tâches rake.
# On ne charge pas la gem ailleurs : la désactiver via sa configuration produirait un avertissement à chaque démarrage.
require "skylight" if ENV["CONTAINER"]&.start_with?("web-")

module Lapin
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # YJIT accélère l'app mais consomme de la mémoire, qui est contrainte sur Scalingo.
    # On l'active donc instance par instance avec ENABLE_YJIT=true.
    # YJIT_MEM_SIZE plafonne, en Mo et par processus, la mémoire qu'il alloue (code compilé et métadonnées).
    config.yjit = ENV["ENABLE_YJIT"] == "true" && { mem_size: Integer(ENV.fetch("YJIT_MEM_SIZE", "64")) }

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    config.time_zone = "Paris" # The timezone is also set on the client side for the FullCalendar plugin.
    # You will need to change it there too if you change it here.

    config.i18n.available_locales = %i[fr]
    config.i18n.default_locale = :fr
    config.i18n.raise_on_missing_translations = true
    config.i18n.load_path += Rails.root.glob("config/locales/**/*.{rb,yml}")
    config.action_mailer.preview_paths = [Rails.root.join("spec/mailers/previews")]
    config.active_model.i18n_customize_full_message = true

    config.x.redis_url = ENV.fetch("REDIS_URL") { "redis://localhost:6379" }

    config.active_support.cache_format_version = 7.1

    redis_settings = {
      connect_timeout: 30, # Defaults to 20 seconds
      read_timeout: 1, # Defaults to 1 second
      write_timeout: 1, # Defaults to 1 second
      reconnect_attempts: 1, # Defaults to 0
    }

    config.cache_store = :redis_cache_store, {
      url: config.x.redis_url,
      namespace: "cache",
      **redis_settings,
    }

    config.x.redis_namespace = "app"

    # Avec cette configuration, on crée un cookie qui expire au bout de 8 heures
    # Cette date d'expiration est mise à jour à chaque requête.
    # L'expiration est aussi gérée avec le module Timeoutable de Devise, qui indique le temps entre le login et la déconnexion.
    # L'utilisateur peut être obligé à se reconnecter par Devise::Timeoutable même si le cookie n'a pas expiré.
    config.session_store :cookie_store, key: "_rdv_sp_session", expire_after: 8.hours

    # Devise layout
    config.to_prepare do
      [Devise::RegistrationsController, Devise::SessionsController, Devise::ConfirmationsController, Devise::PasswordsController, Devise::InvitationsController].each do |controller|
        controller.layout "application_agent_config"
      end
    end

    config.exceptions_app = routes # Permet les pages d'erreur custom

    # Les données dans les colonnes chiffrées sont stockées en base de données en utilisant SHA1. Depuis Rails 7.1,
    # SHA256 est utilisé par défaut. Pour retirer la ligne suivante, il faudrait migrer les données chiffrées.
    config.active_record.encryption.hash_digest_class = OpenSSL::Digest::SHA1
    config.active_record.async_query_executor = :global_thread_pool
    config.active_record.global_executor_concurrency = 4 # update the pool size in database.yml if you change this

    config.to_prepare do
      Doorkeeper::AuthorizationsController.layout "application_agent_config" # Lors de l'authorisation d'une application oauth
      Doorkeeper::AuthorizedApplicationsController.layout "application_agent_config"
    end
  end
end
