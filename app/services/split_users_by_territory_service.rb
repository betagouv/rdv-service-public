# Migration ponctuelle : un usager ne doit appartenir qu'à un seul territoire (cf #6237).
#
# Ce service détecte les familles d'usagers (un responsable et ses proches, sur un seul niveau)
# dont les membres sont rattachés à des organisations de plusieurs territoires. Pour chacune de ces familles :
#
# - les fiches d'origine restent dans le territoire "principal" de la famille (celui de son RDV le plus récent,
#   ou à défaut le plus petit id de territoire) ;
# - toute la famille est dupliquée dans chacun des autres territoires, les copies des proches ayant pour
#   responsable la copie du responsable ;
# - les données propres à un territoire (profils d'organisation, annotations, participations, files d'attente,
#   reçus, invitations, rdv_plans, références externes, référents) sont déplacées vers la copie de ce territoire.
#
# Les données non liées à un territoire (historique PaperTrail, profil AMI, identifiants FranceConnect / ProConnect,
# token d'invitation) restent sur la fiche d'origine.
#
# Les déplacements de données se font en masse, sans callbacks ni webhooks, pour ne pas notifier massivement
# les partenaires d'une migration technique.
#
# Usage :
#   SplitUsersByTerritoryService.perform_with                 # toutes les familles
#   SplitUsersByTerritoryService.perform_with(dry_run: true)  # log + rollback
class SplitUsersByTerritoryService < BaseService
  # Attributs qui ne doivent pas être dupliqués (unicité ou identification SSO non cloisonnée par territoire)
  ATTRIBUTES_NOT_COPIED = %w[
    rdv_invitation_token rdv_invitation_token_updated_at
    franceconnect_openid_sub logged_once_with_franceconnect pro_connect_openid_sub
  ].freeze

  FAMILY_ROOT_ID_SQL = Arel.sql("COALESCE(users.responsible_id, users.id)")

  def initialize(dry_run: false)
    @dry_run = dry_run
  end

  def perform
    family_root_ids.each do |root_id|
      # le responsable en premier, pour que les copies des proches puissent pointer vers sa copie
      family = [User.find_by(id: root_id), *User.where(responsible_id: root_id).order(:id)].compact

      ActiveRecord::Base.transaction do
        split_family(family)
        raise ActiveRecord::Rollback if @dry_run
      end
    end
  end

  # Id du responsable de chaque famille dont les membres sont dans plusieurs territoires
  def family_root_ids
    User.joins(:organisations)
      .group(FAMILY_ROOT_ID_SQL)
      .having("COUNT(DISTINCT organisations.territory_id) > 1")
      .order(FAMILY_ROOT_ID_SQL)
      .pluck(FAMILY_ROOT_ID_SQL)
  end

  private

  def split_family(family)
    territory_ids = Organisation.joins(:user_profiles).where(user_profiles: { user_id: family }).distinct.pluck(:territory_id)
    primary_territory_id = primary_territory_id(family, territory_ids)

    log("Famille #{family.map(&:id)} : territoire principal #{primary_territory_id}, copies dans #{territory_ids - [primary_territory_id]}")

    other_territory_ids = territory_ids - [primary_territory_id]

    other_territory_ids.each do |territory_id|
      clones = family.each_with_object({}) do |member, clones_by_id|
        clones_by_id[member.id] = clone_user!(member, responsible: clones_by_id[member.responsible_id])
      end
      # Seulement une fois toutes les copies créées (cf commentaire dans clone_user!)
      family.each { |member| move_territory_data!(member, clones[member.id], territory_id) }
    end

    # Les référents copiés vers d'autres territoires sont retirés des originaux s'ils ne travaillent pas dans le territoire principal
    ReferentAssignation.where(user: family, agent_id: agent_ids_in(other_territory_ids))
      .where.not(agent_id: agent_ids_in(primary_territory_id))
      .delete_all
  end

  # Territoire du RDV le plus récent de la famille, sinon le plus petit id de territoire
  def primary_territory_id(family, territory_ids)
    Participation.joins(rdv: :organisation)
      .where(user: family, organisations: { territory_id: territory_ids })
      .order("rdvs.starts_at DESC")
      .pick("organisations.territory_id") || territory_ids.min
  end

  def clone_user!(user, responsible:)
    clone = user.dup
    clone.assign_attributes(ATTRIBUTES_NOT_COPIED.index_with(nil))
    # La copie du responsable n'a pas encore de user_profiles à ce stade, donc le callback
    # set_organisation_ids_from_responsible n'ajoute aucune organisation à la copie du proche.
    clone.responsible = responsible
    clone.created_at = user.created_at
    clone.skip_webhooks = true
    clone.save!(validate: false) # on duplique tel quel, même si la fiche d'origine n'est plus valide
    clone
  end

  def move_territory_data!(original, clone, territory_id)
    organisation_ids = Organisation.where(territory_id:).select(:id)
    rdv_ids = Rdv.where(organisation_id: organisation_ids).select(:id)
    motif_ids = Motif.where(organisation_id: organisation_ids).select(:id)

    [
      UserProfile.where(organisation_id: organisation_ids),
      Annotation.where(territory_id:),
      Participation.where(rdv_id: rdv_ids),
      FileAttente.where(rdv_id: rdv_ids),
      Receipt.where(organisation_id: organisation_ids),
      RdvInvitation.where(motif_id: motif_ids),
      RdvPlan.where(motif_id: motif_ids).or(RdvPlan.where(motif_id: nil, rdv_id: rdv_ids)),
    ].each { |relation| relation.where(user_id: original.id).update_all(user_id: clone.id) } # rubocop:disable Rails/SkipsModelValidations

    ExternalReference.where(item: original, territory_id:).update_all(item_id: clone.id) # rubocop:disable Rails/SkipsModelValidations

    # Les référents qui travaillent dans le territoire sont copiés (et retirés de l'original plus tard si besoin)
    ReferentAssignation.where(user_id: original.id, agent_id: agent_ids_in(territory_id)).pluck(:agent_id).each do |agent_id|
      ReferentAssignation.insert({ user_id: clone.id, agent_id: }) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def agent_ids_in(territory_id)
    AgentRole.joins(:organisation).where(organisations: { territory_id: }).select(:agent_id)
  end

  def log(message)
    Rails.logger.info(message)
  end
end
