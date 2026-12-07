require "administrate/base_dashboard"

class TerritoryDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    departement_number: Field::String,
    name: Field::String,
    category: Field::Select.with_options(collection: Compte::CATEGORIES),
    organisations: Field::HasMany.with_options(sort_by: :name, direction: :asc),
    operator: Field::BelongsTo,
    admin_agents: Field::HasMany,
    territory_tags: Field::HasMany,
    tags: Field::HasMany,
    agent_territorial_access_rights: Field::HasMany,
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
    work_on_sunday: Field::Boolean,
    force_2fa_for_agents: Field::Boolean,
    siret: SiretField,
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    departement_number
    category
    name
    territory_tags
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    id
    name
    departement_number
    work_on_sunday
    force_2fa_for_agents
    admin_agents
    agent_territorial_access_rights
    organisations
    category
    territory_tags
    operator
    siret
    created_at
    updated_at
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  FORM_ATTRIBUTES = %i[
    name
    admin_agents
    category
    tags
    operator
    departement_number
    work_on_sunday
    force_2fa_for_agents
    siret
  ].freeze

  def display_resource(territory)
    "Territory ##{territory.id} - #{territory.name} (#{territory.departement_number})"
  end
end
