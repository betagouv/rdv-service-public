require "administrate/base_dashboard"

class AgentDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    email: CopyableEmailField,
    first_name: Field::String,
    last_name: Field::String,
    organisations: Field::HasMany,
    roles: Field::HasMany,
    admin_territories: Field::HasMany,
    territorial_roles: Field::HasMany,
    agent_territorial_access_rights: Field::HasMany,
    services: Field::HasMany,
    agent_services: Field::HasMany,
    rdvs: Field::HasMany.with_options(sort_by: :starts_at, direction: :desc),
    invitation_sent_at: Field::DateTime,
    last_sign_in_at: Field::DateTime,
    pro_connect_openid_sub: Field::String,
    pro_connect_idp_id: Field::String,
    pro_connect_2fa_active: Field::Boolean,
    sensitive_account: Field::Boolean,
    deleted_at: Field::DateTime,
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    email
    first_name
    last_name
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    id
    email
    first_name
    last_name
    roles
    agent_services
    territorial_roles
    agent_territorial_access_rights
    rdvs
    invitation_sent_at
    last_sign_in_at
    pro_connect_openid_sub
    pro_connect_idp_id
    pro_connect_2fa_active
    sensitive_account
    created_at
    deleted_at
    updated_at
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  FORM_ATTRIBUTES = %i[
    email
    first_name
    last_name
    organisations
    services
    admin_territories
    pro_connect_openid_sub
    pro_connect_idp_id
    deleted_at
  ].freeze

  def display_resource(agent)
    "Agent ##{agent.id} - #{agent.full_name}"
  end
end
