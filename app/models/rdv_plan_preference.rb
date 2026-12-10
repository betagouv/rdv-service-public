class RdvPlanPreference < ApplicationRecord
  belongs_to :agent
  belongs_to :oauth_application, class_name: "Doorkeeper::Application", optional: true

  validates :oauth_application_id, uniqueness: { scope: :agent_id }
end
