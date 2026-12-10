class RdvInvitationBlueprint < Blueprinter::Base
  include ConditionalAssociations

  identifier :id

  fields :cancelled, :rdv_id, :created_at, :updated_at

  conditional_association(:motif, MotifBlueprint, included_by_default: false)
  conditional_association(:lieu, LieuBlueprint, included_by_default: false)
  conditional_association(:inviting_agent, AgentBlueprint, included_by_default: false)
  conditional_association(:user, UserBlueprint, included_by_default: false)
end
