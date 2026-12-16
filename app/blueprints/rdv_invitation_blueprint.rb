class RdvInvitationBlueprint < Blueprinter::Base
  identifier :id

  fields :cancelled, :rdv_id, :created_at, :updated_at

  association :motif, blueprint: MotifBlueprint
  association :lieu, blueprint: LieuBlueprint
  association :inviting_agent, blueprint: AgentBlueprint, if: ->(_field_name, _rdv_invitation, options) { options[:include_all_associations] || "inviting_agent".in?(Array(options["include"])) }

  field :user do |rdv_invitation, _options|
    { id: rdv_invitation.user_id }
  end
end
