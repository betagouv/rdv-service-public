# The purpose of this script is to merge the data of 2 agents together.
# The source agent data will be merged into the destination agent data
# The script updates data from the following tables:
# absences
# agent_roles
# agent_teams
# agent_territorial_access_rights
# agents_rdvs
# exports
# instance_exports
# plage_ouvertures
# referent_assignations
# sector_attributions

# Usage: rails runner scripts/merge_two_agents.rb <source_id_or_email> <dest_id_or_email>

source_id_or_email = ARGV[0]
dest_id_or_email = ARGV[1]

source = Agent.where(id: source_id_or_email).or(Agent.where(email: source_id_or_email)).sole
dest = Agent.where(id: dest_id_or_email).or(Agent.where(email: dest_id_or_email)).sole

if source.organisations.many? || dest.organisations.many?
  puts "Both Agents must belong to only one organisation"
  exit 1
end

if source.organisations.ids != dest.organisations.ids
  puts "Both Agents must belong to the same organisation"
  exit 1
end

puts "Merging Agent(##{source.id} - #{source.email}) into Agent(##{dest.id} - #{dest.email})"

Agent.transaction do
  puts "---Merging Absences---"
  source.absences.update!(agent_id: dest.id)

  puts "---Merging Roles---"
  source_role = source.roles.first
  destination_role = dest.roles.first

  destination_role.destroy!
  source_role.update!(agent_id: dest.id)

  puts "---Merging Teams---"
  teams_to_add_to_destination = source.agent_teams.where.not(team_id: dest.teams.ids)

  teams_to_add_to_destination.update!(agent_id: dest.id)
  source.agent_teams.reload.destroy_all

  puts "---Merging Agent Rdvs---"
  rdv_ids_already_with_dest = dest.agents_rdvs.pluck(:rdv_id)
  source.agents_rdvs.where(rdv_id: rdv_ids_already_with_dest).destroy_all
  source.agents_rdvs.reload.update!(agent_id: dest.id)

  puts "---Merging Plage Ouvertures---"
  source.plage_ouvertures.each do |po|
    po.ignore_benign_errors = true
    po.update!(agent_id: dest.id)
  end

  puts "---Merging Referent Assignations---"
  source.referent_assignations.update!(agent_id: dest.id)

  puts "---Merging Sector Attributions---"
  source.sector_attributions.update!(agent_id: dest.id)

  puts "---Merging Territorial Access Rights---"
  source.agent_territorial_access_rights.find_each do |source_rights|
    dest_rights = dest.agent_territorial_access_rights.find_or_initialize_by(territory_id: source_rights.territory_id)
    %i[territory_admin allow_to_manage_teams allow_to_manage_access_rights allow_to_invite_agents].each do |right|
      dest_rights[right] ||= source_rights[right]
    end
    dest_rights.save!
  end
  source.agent_territorial_access_rights.reload.destroy_all

  puts "---Merging Exports---"
  Export.where(agent_id: source.id).update!(agent_id: dest.id)
  source.instance_exports.update!(agent_id: dest.id)

  puts "---Deleting Source Agent---"

  Agent.find(source.id).destroy!

  puts "---Merge completed---"
end
