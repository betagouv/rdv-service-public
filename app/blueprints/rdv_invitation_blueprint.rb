class RdvInvitationBlueprint < Blueprinter::Base
  include ConditionalAssociations

  identifier :id

  fields :cancelled, :rdv_id, :created_at, :updated_at

  association :motif, blueprint: MotifBlueprint
  association :lieu, blueprint: LieuBlueprint
  conditional_association(:inviting_agent, AgentBlueprint, included_by_default: false)

  field :user do |rdv_invitation, _options|
    { id: rdv_invitation.user_id }
  end
end
