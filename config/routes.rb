Rails.application.routes.draw do
  mount Rswag::Ui::Engine => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"

  # AgentConnect est l'ancien nom de ProConnect. On garde l'ancienne route pour la compatibilité.
  get "agent_connect/auth" => "pro_connect#auth", as: :pro_connect_auth
  get "agent_connect/callback" => "pro_connect#callback", as: :pro_connect_callback

  get "franceconnect_v2/auth" => "france_connect_v2#auth"
  get "franceconnect_v2/callback" => "france_connect_v2#callback"
  get "franceconnect_v2/post_logout" => "france_connect_v2#post_logout"
  get "franceconnect_v2/sector_identifier" => "static_pages#france_connect_sector_identifier"

  devise_for :super_admins # necessary for helpers like super_admin_signed_in?
  devise_scope :super_admin do
    get "omniauth/github/callback" => "omniauth_callbacks#github"
  end

  ## OAUTH PROVIDER ##
  use_doorkeeper do
    skip_controllers :applications # Ces routes permettent de configurer les applications OAuth autorisées
    # Par soucis de sécurité, on préfère les fermer, et permettre la configuration de ces applications uniquement par des devs en console.
    # voir scripts/create_oauth_application.rb
  end

  ## ADMIN ##
  get "connexion_super_admins", to: "welcome#super_admin"

  delete "super_admins/sign_out" => "super_admins/sessions#destroy"

  namespace :super_admins do
    resources :agents, except: [:destroy] do
      get "sign_in_as", on: :member
      post :invite, on: :member
      resources :migrations, only: %i[new create]
      post :toggle_feature, on: :member, as: :toggle_feature
    end
    resources :agent_roles, only: %i[show edit update destroy]
    resources :agent_territorial_access_rights, only: %i[show edit update]
    resources :agent_services, only: %i[show destroy]
    resources :user_profiles, only: %i[destroy]
    resources :super_admins, only: %i[index destroy]
    resources :organisations do
      member do
        post :create_france_connect_motifs
      end
    end
    resources :operators
    resources :operator_managers
    resources :services
    resources :motifs
    resources :lieux
    resources :territories, except: %i[new create]
    resources :territory_creation_requests, only: %i[index edit update]
    resources :accounts_for_crm, only: %i[index edit update]
    resources :users
    resources :comptes, only: %i[new create]
    resources :rdvs, only: %i[show]
    resources :prescripteurs, only: %i[show]
    resources :tags
    resources :oauth_applications, only: %i[index show edit update]
    root to: "agents#index"

    authenticate :super_admin do
      mount GoodJob::Engine => "good_job"
    end
  end
  get "super_admin", to: redirect("super_admins", status: 301)

  ## APP ##
  devise_for :users

  devise_scope :user do
    get    "users/sign_in",  to: "users/sessions#new",          as: "new_user_session"
    delete "users/sign_out", to: "users/sessions#destroy",      as: "destroy_user_session"
    get    "users/edit",     to: "users/registrations#edit",    as: "edit_user_registration"
    patch  "users",          to: "users/registrations#update",  as: "user_registration"
    delete "users",          to: "users/registrations#destroy"
  end

  namespace :users do
    resource :rdv_wizard_step, only: %i[new create]
    # pour éviter les 404 lors d’un refresh après un premier post qui a rendu :new
    get :rdv_wizard_step, to: redirect(path: "/users/rdv_wizard_step/new")
    # show, creneaux et visio sont rate limités par IP quand invitation_token est présent (voir config/initializers/rack_attack.rb)
    resources :rdvs, only: %i[index show edit update] do
      resources :participations, only: %i[index create]
      put "participations/cancel", to: "participations#cancel"
      member do
        get :creneaux
        get :ics
        put :cancel
        # << REMOVE AFTER 03/02/2027
        # Remplacée par visio_from_token, on la garde pour les notifications déjà envoyées
        get :visio
        # >> REMOVE AFTER 03/02/2027
      end
    end

    resource :user_name_initials_verification, only: %i[new create], controller: "user_name_initials_verification"
    # pour éviter les 404 lors d’un refresh après avoir entré des lettres qui ne marchent pas
    get :user_name_initials_verification, to: redirect(path: "/users/user_name_initials_verification/new")

    post "file_attente", to: "file_attentes#create_or_delete"

    # Rate limité par IP (voir config/initializers/rack_attack.rb)
    get "file_attente/unsubscribe/:token", to: "file_attentes#unsubscribe", as: "unsubscribe_file_attente"

    resource :sessions_by_code, only: %i[new create], controller: "sessions_by_code" do
      collection do
        get :liste_fiches_usagers
        post :choix_fiche_usager
      end
    end
    resources :login_codes, only: %i[create]
    get "login_codes", to: redirect(path: "/users/sign_in")
  end
  scope path: "stats", as: :stats, controller: "stats" do
    get "/", action: "index"
    get :territories
    get :territory
    get :territory_rdvs
    get :lieux_map_data, format: :json
  end

  authenticate :user do
    get "/users/informations", to: "users/users#edit"
    patch "users/informations", to: "users/users#update"
    resource :email_change_request, only: %i[new create], controller: "users/email_change_requests", path: "users/email_change"
    resource :email_change_confirmation, only: %i[new create], controller: "users/email_change_confirmations", path: "users/email_change/confirmation"
    get "users/email_change/confirmation", to: "users/email_change_confirmations#new"
    resources :relatives, except: %i[index show], controller: "users/relatives"
  end

  authenticated :user do
    get "/users/rdvs", to: "users/rdvs#index"
  end

  devise_for :agents, controllers: {
    invitations: "admin/territories/invitations_devise", # only using the accept route here
    sessions: "agents/sessions",
    passwords: "agents/passwords",
  }

  devise_scope :agent do
    get "agents/sign_out", to: "agents/sessions#destroy" # Utilisé par les clients Oauth pour se déconnecter

    get "agents/edit" => "agents/registrations#edit", as: "edit_agent_registration"
    put "agents" => "agents/registrations#update", as: "agent_registration"
    delete "agents" => "agents/registrations#destroy", as: "delete_agent_registration"

    get "agents/mot_de_passe/edit" => "agents/mot_de_passes#edit", as: "edit_agent_mot_de_passes"
    put "agents/mot_de_passe" => "agents/mot_de_passes#update", as: "agent_mot_de_passes"

    namespace :agents do
      resource :sign_in_code_verification, only: %i[new create] do
        post :resend, on: :collection
      end
      resource :pro_connect_step_up, only: %i[new create], controller: "pro_connect_step_up"
      resource :pro_connect_linking, only: %i[show create], controller: "pro_connect_linking"
      resource :two_factor_verification, only: %i[new create], controller: "two_factor_verifications" do
        get :code
        post :verify
        post :resend
      end
      resource :preferences, only: %i[show update]
      resource :calendar_sync, only: %i[show], controller: :calendar_sync do
        resource :caldav_sync, only: %i[show edit update destroy], controller: :caldav_sync do
          patch :update_password
          post :calendar_selection
          patch :update_display
        end
        resources :logs, only: %i[index], controller: :external_calendar_sync_executions
        resource :webcal_sync, only: %i[show update], controller: :webcal_sync
        resource :outlook_sync, only: %i[show destroy], controller: :outlook_sync
      end

      resources :rdvs, only: %i[show] do
        member do
          # << REMOVE AFTER 03/02/2027
          # Remplacée par visio_from_token, on la garde pour les notifications déjà envoyées
          get :visio
          # >> REMOVE AFTER 03/02/2027
          post :create_visio_room
        end
      end

      resources :rdv_plans, only: %i[show] do
        member do
          get :edit_motif
          patch :update_motif

          patch :update_agent

          get :edit_preference
          patch :update_preference
          delete :destroy_preference

          get :edit_starts_at
          patch :update_starts_at

          get :edit_starts_at_and_duration
          patch :update_starts_at_and_duration

          get :edit_rdv_invitation
          patch :update_rdv_invitation

          get :edit_lieu
          patch :update_lieu

          get :edit_user
          post :create_rdv
          post :create_and_send_rdv_invitation

          get :rdv
          get :rdv_invitation
        end
      end

      resources :users, only: [] do
        collection do
          get "search"
        end
      end
      resources :agents, only: [] do
        collection do
          get "search"
        end
      end
      # Listes complètes, chargées à la demande par les filtres de la liste des RDV
      resources :motifs, only: :index
      resources :lieux, only: :index
      resources :organisations, only: :index

      resources :territories, only: %i[new create]
      resources :territory_creation_requests, only: %i[new create]
      get "inscription_via_operateur", to: "inscription_via_operateur#show", as: :inscription_via_operateur
      resources :instance_exports, only: %i[index]
      resources :exports, only: %i[index] do
        get :download
      end
    end

    get "omniauth/microsoft_graph/callback" => "omniauth_callbacks#microsoft_graph"
    get "omniauth/rdvservicepublic/callback" => "admin/instance_exports#oauth_callback"

    get "agents/blog/posts" => "agents/blog/posts#index"
  end

  get "/calendrier/:id", controller: :ics_calendar, action: :show, as: :ics_calendar

  namespace "admin" do
    namespace :api, defaults: { format: :json } do
      namespace :agenda do
        resources :plage_ouvertures, only: [:index]
        resources :rdvs, only: [:index]
        resources :absences, only: [:index]
        resources :external_calendar_events, only: [:index]
      end
    end
    resources :territories, only: %i[edit update show] do
      scope module: "territories" do
        resources :agent_roles, only: %i[update create destroy]
        resources :agent_territorial_access_rights, only: %i[update]
        resources :agent_territorial_roles, only: %i[] do
          collection do
            put :create_or_destroy
          end
        end
        resources :webhook_endpoints, except: %i[show]
        resources :organisations, only: %i[new create index] do
          member do
            patch :close
            get :confirm_reopen
            post :reopen
            post :join
          end
        end
        resources :agents, only: %i[index new create edit] do
          member do
            put :territory_admin
            patch :update_services
            patch :update_teams
          end
        end
        resources :teams, except: :show
        resources :motifs, only: %i[index new create destroy] do
          collection do
            get :batch_edit
            post :batch_update
          end
          member do
            post :archive
            post :unarchive
          end
        end
        resource :user_fields, only: %i[edit update]
        resource :rdv_fields, only: %i[edit update]
        resource :calendar_settings, only: %i[edit update]
        resource :security_settings, only: %i[edit update]
        resource :motif_fields, only: %i[edit update]
        resource :motif_categories, only: %i[update]
        resources :zone_imports, only: %i[new create]
        resources :zones, only: [:index] # exports only
        resource :services, only: %i[new create edit] do
          put "toggle/:service_id", to: "services#toggle", as: :toggle
        end
        resource :sectorization, only: [:show]
        resources :sectors do
          resources :zones
          resources :sector_attributions, only: %i[new create destroy], as: :attributions
          delete "/zones" => "zones#destroy_multiple"
        end
        get "sectorisation_test" => "sectorisation_tests#search"
      end
    end

    resources :organisations, only: %i[index show edit update] do
      collection do
        get "configuration", to: "organisations/configurations#index"
      end
      get "creneaux_search" => "creneaux_search#index"
      get "creneaux_search/selection_creneaux" => "creneaux_search#selection_creneaux"
      # Lien très utilisé pour la duplication de RDV
      # il permet de reprendre un RDV, éventuellement pour un autre motif
      # https://zammad10.ethibox.fr/#ticket/zoom/3044
      # On le garde pour la rétrocompatibilité après le renommage de la route.
      get "agent_searches", to: redirect(path: "/admin/organisations/%{organisation_id}/creneaux_search")
      get "slots", to: redirect(path: "/admin/organisations/%{organisation_id}/creneaux_search/selection_creneaux")

      resources :instance_exports, only: %i[index new update show] do
        member do
          patch :archive_motifs
        end
      end
      resources :lieux, except: :show do
        member do
          post :close
          post :reopen
        end
      end

      resources :motifs do
        member do
          post :archive
          post :unarchive
          get :edit_consignes
          patch :update_consignes
          get :edit_advanced_options
          patch :update_advanced_options
        end
      end
      resources :rdvs_collectifs, only: %i[index new create edit update] do
        collection do
          resources :motif_selections, only: [:index], as: :rdvs_collectif_motif_selections, controller: "rdvs_collectifs/motif_selections"
        end
      end
      resources :rdvs, except: [:new] do
        resources :participations, only: %i[update destroy]
        resource :user_in_waiting_room, only: [:create]
        member do
          get :download_participants
          post :send_reminder_manually
          put :update_status
          get :versions
        end
        collection do
          post :participations_export
          post :export
          get :a_renseigner
        end
      end

      resources :rdv_invitations, only: %i[new create show] do
        collection do
          get :edit_user
          patch :create_user

          get :edit_motif

          get :creneaux_preview_frame
        end
        member do
          get :show_confirmation
          patch :cancel
        end
      end

      scope module: "organisations" do
        resource :online_booking, only: %i[show edit update] do
          member do
            get :edit_user_type
            patch :update_user_type
          end
        end

        namespace :online_booking do
          resources :motifs, only: %i[show edit update] do
            member do
              post :update_bookable_by
              get :edit_user_type
              patch :update_user_type
              get :edit_instructions
              patch :update_instructions
              get :edit_sectorisation
              patch :update_sectorisation
            end
          end
        end

        resource :configuration, only: [:show]
        resources :stats, only: :index do
          collection do
            get :rdvs
          end
        end
      end
      resources :users do
        member do
          get :link_to_organisation
          get :responsible_candidates
          patch :change_responsible
          patch :detach_from_responsible
        end
        collection do
          get :search
        end
        resources :referent_assignations, only: %i[index create destroy]
      end
      resources :agent_intervenants, only: %i[update]
      resources :agents, except: %i[show]
      namespace :planning do
        get :agenda, to: "agendas#show"
        put :toggle_displays, to: "agendas#toggle_displays"

        resources :absences
        resources :plage_ouvertures do
          collection do
            get :calendar
          end
        end
      end
      resources :invitations, only: [] do
        post :reinvite, on: :member
      end
      resource :merge_users, only: %i[new create]
      resource :rdv_wizard_step, only: [:new] do
        get :create
      end
      get "support", to: "static_pages#support"
      resource :prescription, only: [], controller: "prescription" do
        get "search_creneau"
        get "user_selection"
        get "recapitulatif"
        post "create_rdv"
        get "confirmation"
      end
    end
  end

  authenticated :agent do
    root to: "agents/pages#home", as: :authenticated_agent_root
  end
  # cette route est pour les agents redirigés automatiquement après connexion sur un autre domaine
  get "agents/accueil", to: "agents/pages#home", as: :unauthenticated_explicit_agent_root

  get "agents/agenda", to: "agents/agendas#show"

  scope path: "prescripteur", as: "prescripteur", controller: "prescripteur_rdv_wizard" do
    get "start"
    get "new_prescripteur"
    post "store_prescripteur_in_session"
    get "new_beneficiaire"
    post "create_rdv"
    delete "cancel_rdv"
    get "confirmation"
    get "show"
  end

  %w[mds accessibilite mentions_legales cgu cgu_agent politique_de_confidentialite nouvel_espace].each do |page_name|
    get page_name => "static_pages##{page_name}"
  end

  resources :blog_posts, only: %i[index show], path: "nouveautes"

  get "contact", to: redirect("/aide/aiguillage_role", status: 302) # temporary redirect in case we rollback
  namespace :aide do
    get "aiguillage_role" => "pages#aiguillage_role"
    get "aiguillage_usager" => "pages#aiguillage_usager"
    get "aiguillage_agent" => "pages#aiguillage_agent"
    resource :demande_support, only: %i[new create]
  end

  get "/.well-known/microsoft-identity-association" => "static_pages#microsoft_domain_verification", format: :json

  get "health_check" => "health#db_connection"
  get "health/jobs_queues" => "health#jobs_queues"
  get "health/jobs_scheduled" => "health#jobs_scheduled"
  get "health/raise_on_purpose" => "health#raise_on_purpose"

  get "/budget", to: redirect("https://pad.numerique.gouv.fr/rHMnemklQm6Sww5yVCI9ow?view#RDV-Service-Public", status: 302)

  ## Shorten urls for SMS
  # << REMOVE AFTER 01/01/2027
  # On préserve cette route pour la rétrocompatibilité des anciens SMS/ICS envoyés avant qu'on utilise rdv_short_from_token
  get "r", to: redirect("users/rdvs", status: 301), as: "rdvs_short"
  # >> REMOVE AFTER 01/01/2027

  # tkn est obligatoire pour s'assurer qu'il est possible de se connecter
  # Rate limité par IP (voir config/initializers/rack_attack.rb)
  get "r/:tkn" => "redirect#rdv_short_from_token", as: "rdv_short_from_token"

  get "r/:id/cr", to: (redirect do |path_params, req|
    query_params = format_redirect_params(req.params)
    "users/rdvs/#{path_params[:id]}/creneaux#{query_params}"
  end), as: "creneaux_users_rdv_short"

  # << REMOVE AFTER 01/01/2027
  # On préserve la route courte avec id pour la rétrocompatibilité des anciens SMS
  # Rate limité par IP (voir config/initializers/rack_attack.rb)
  get "r/:id/:tkn" => "redirect#rdv_short", as: "rdv_short"
  # >> REMOVE AFTER 01/01/2027

  get "v/:token" => "visios#show", as: "visio_from_token"

  # Rate limité par IP (voir config/initializers/rack_attack.rb)
  get "prdv", to: "redirect#reprendre_rdv_from_participation_invitation_token", as: "reprendre_rdv_from_participation_invitation_token_short"

  get "invit/:rdv_invitation_token", to: "rdv_invitations#show", as: "rdv_invitations"

  # Ça devrait être un post, mais ça compliquerait beaucoup la logique de CreneauWizardForUsers::Steps::CreneauSelection#wizard_after_creneau_selection_path
  get "invit/:rdv_invitation_token/prendre_rdv", to: "rdv_invitations#create_rdv", as: "rdv_invitations_create_rdv"

  def format_redirect_params(params)
    # we rename the short parameter tkn
    params[:invitation_token] ||= params.delete(:tkn) if params[:tkn]
    params.delete(:id) # id is passed through path_params
    params.values.any? ? "?#{params.to_query}" : ""
  end

  # short public link
  get "org/:organisation_id(/:org_slug)" => "search#public_link_with_internal_organisation_id", as: :public_link_to_org
  get "org/ext/:territory/:organisation_external_id(/:org_slug)" => "search#public_link_with_external_organisation_id", as: :public_link_to_external_org
  get "motif/:public_link_id(/:motif_slug)" => "search#public_link_with_public_motif_id", as: :public_link_to_motif
  get "/creneaux", to: "search#public_link_to_creneaux"

  # resin public link
  get "resin/:external_organisation_ids" => "search#resin"

  get "prendre_rdv_prescripteur" => "search#prescripteur", as: :prendre_rdv_prescripteur

  ##

  get "accueil_mds", to: redirect("presentation_agent", status: 307)
  get "presentation_agent" => "static_pages#presentation_for_agents"
  get "webinaire" => "static_pages#webinaire"
  get "fonctionnalites" => "static_pages#fonctionnalites"

  resource :onboarding, controller: :onboarding do
    get "step_1"
    get "step_2"
    get "step_3"
    get "usager"
    get "webinaire"
    get "help_needed"
  end

  root "search#home"

  # Rate limité par IP quand invitation_token est présent (voir config/initializers/rack_attack.rb)
  get "/prendre_rdv", to: "search#search_rdv"

  # temporary route after admin namespace introduction
  get "/organisations/*rest", to: redirect("admin/organisations/%{rest}")
  post "/inbound_emails/sendinblue", controller: :inbound_emails, action: :brevo # TODO: supprimer après la transition
  post "/inbound_emails/brevo", controller: :inbound_emails, action: :brevo

  # This route redirects invitations to rdv-insertion so that rdv-insertion
  # can use rdvs domain name in their emails
  get "/i/r/:uuid", to: redirect { |path_params, _|
    "#{ENV['RDV_INSERTION_HOST']}/r/#{path_params[:uuid]&.strip}"
  }

  if Rails.env.development?
    # LetterOpener
    mount LetterOpenerWeb::Engine, at: "/letter_opener"
  end

  ## APIs
  draw :api

  # Évite de casser les anciennes routes vers l'agenda, les plages et les absences
  draw :legacy_planning_routes_redirects

  draw :operators

  match "/400", to: "errors#bad_request", via: :all
  match "/404", to: "errors#not_found", via: :all
  match "/500", to: "errors#internal_server_error", via: :all

  get "robots.txt" => "robots#robots"
end
