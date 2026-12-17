class RdvInvitationBlueprint < Blueprinter::Base
  identifier :id

  fields :cancelled, :rdv_id, :created_at, :updated_at

  association :motif, blueprint: MotifBlueprint
  association :lieu, blueprint: LieuBlueprint
  association :inviting_agent, blueprint: AgentBlueprint

  field :user do |rdv_invitation, options|
    { id: rdv_invitation.user_id, external_id: rdv_invitation.user.external_id_for(options[:oauth_application_id]) }
  end
end
