# Migration ponctuelle : un usager ne doit appartenir qu'à un seul territoire (cf #6237).
#
# Ce service détecte les familles d'usagers (un responsable et ses proches, reliés par users.responsible_id,
# sur un seul niveau : un proche ne peut pas être responsable) dont les membres sont rattachés à des
# organisations de plusieurs territoires. Pour chacune de ces familles :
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
#   SplitUsersByTerritoryService.perform_with                         # toutes les familles
#   SplitUsersByTerritoryService.perform_with(dry_run: true)          # log + rollback
#   SplitUsersByTerritoryService.perform_with(user_ids: [123, 456])   # seulement les familles de ces usagers
class SplitUsersByTerritoryService < BaseService
  # Attributs qui ne doivent pas être dupliqués (unicité ou identification SSO non cloisonnée par territoire)
  ATTRIBUTES_NOT_COPIED = %w[
    rdv_invitation_token rdv_invitation_token_updated_at
    franceconnect_openid_sub logged_once_with_franceconnect pro_connect_openid_sub
  ].freeze

  FAMILY_ROOT_ID_SQL = "COALESCE(users.responsible_id, users.id)".freeze

  attr_reader :counters

  def initialize(dry_run: false, user_ids: nil)
    @dry_run = dry_run
    @user_ids = user_ids
    @counters = Hash.new(0)
  end

  def perform
    log("=== SÉPARATION DES USAGERS PAR TERRITOIRE#{' (DRY RUN)' if @dry_run} ===")

    family_root_ids.each do |root_id|
      family = User.where(id: root_id).or(User.where(responsible_id: root_id)).order(Arel.sql("responsible_id NULLS FIRST"), :id).to_a
      split_family(family)
    end

    log("✅ Terminé : #{counters.inspect}")
    counters
  end

  # Id du responsable de chaque famille dont les membres sont dans plusieurs territoires.
  # Couvre à la fois les usagers multi-territoires et les familles dont les membres sont dans des territoires différents.
  def family_root_ids
    scope = User.joins(:organisations)
    scope = scope.where("#{FAMILY_ROOT_ID_SQL} IN (?)", User.unscoped.where(id: @user_ids).select(Arel.sql(FAMILY_ROOT_ID_SQL))) if @user_ids

    scope.group(Arel.sql(FAMILY_ROOT_ID_SQL))
      .having("COUNT(DISTINCT organisations.territory_id) > 1")
      .order(Arel.sql(FAMILY_ROOT_ID_SQL))
      .pluck(Arel.sql(FAMILY_ROOT_ID_SQL))
  end

  private

  # family : le responsable d'abord, puis ses proches (ou un proche seul si son responsable a été supprimé)
  def split_family(family)
    territory_ids = Organisation.joins(:user_profiles).where(user_profiles: { user_id: family.map(&:id) }).distinct.pluck(:territory_id)
    return if territory_ids.size <= 1

    primary_territory_id = primary_territory_id(family, territory_ids)
    other_territory_ids = territory_ids.sort - [primary_territory_id]

    log("👪 Famille #{family.map(&:id).inspect} : territoire principal #{primary_territory_id}, copies dans #{other_territory_ids.inspect}")

    ActiveRecord::Base.transaction do
      # copies de chaque membre dans chaque autre territoire : { territory_id => { original_user_id => copie } }
      clones = other_territory_ids.index_with do |territory_id|
        family.each_with_object({}) do |member, clones_by_original_id|
          clones_by_original_id[member.id] = clone_user!(member, territory_id, responsible: clones_by_original_id[member.responsible_id])
        end
      end

      # Une fois toutes les copies créées seulement (cf commentaire dans clone_user!)
      clones.each do |territory_id, clones_by_original_id|
        family.each { |member| move_territory_data!(member, clones_by_original_id[member.id], territory_id) }
      end

      move_referent_assignations!(family, clones, primary_territory_id)

      counters[:families] += 1
      raise ActiveRecord::Rollback if @dry_run
    end
  end

  # Territoire du RDV le plus récent de la famille, sinon le plus petit id de territoire
  def primary_territory_id(family, territory_ids)
    Participation.joins(rdv: :organisation)
      .where(user_id: family.map(&:id), organisations: { territory_id: territory_ids })
      .order("rdvs.starts_at DESC")
      .pick("organisations.territory_id") || territory_ids.min
  end

  def clone_user!(user, territory_id, responsible:)
    clone = user.dup
    clone.assign_attributes(ATTRIBUTES_NOT_COPIED.index_with(nil))
    # La copie du responsable n'a pas encore de user_profiles à ce stade, donc le callback
    # set_organisation_ids_from_responsible n'ajoute aucune organisation à la copie du proche.
    clone.responsible = responsible
    clone.created_at = user.created_at
    clone.skip_webhooks = true
    clone.save!(validate: false) # on duplique tel quel, même si la fiche d'origine n'est plus valide

    counters[:users_cloned] += 1
    log("  ➕ Usager #{user.id} dupliqué en #{clone.id} pour le territoire #{territory_id}")
    clone
  end

  def move_territory_data!(original, clone, territory_id)
    organisation_ids = Organisation.where(territory_id:).select(:id)
    rdv_ids = Rdv.where(organisation_id: organisation_ids).select(:id)
    motif_ids = Motif.where(organisation_id: organisation_ids).select(:id)

    # rubocop:disable Rails/SkipsModelValidations
    {
      user_profiles: UserProfile.where(user_id: original.id, organisation_id: organisation_ids),
      annotations: Annotation.where(user_id: original.id, territory_id:),
      participations: Participation.where(user_id: original.id, rdv_id: rdv_ids),
      file_attentes: FileAttente.where(user_id: original.id, rdv_id: rdv_ids),
      receipts: Receipt.where(user_id: original.id, organisation_id: organisation_ids),
      rdv_invitations: RdvInvitation.where(user_id: original.id, motif_id: motif_ids),
      rdv_plans: RdvPlan.where(user_id: original.id, motif_id: motif_ids)
        .or(RdvPlan.where(user_id: original.id, motif_id: nil, rdv_id: rdv_ids)),
    }.each { |name, relation| counters[name] += relation.update_all(user_id: clone.id) }

    counters[:external_references] += ExternalReference
      .where(item_type: "User", item_id: original.id, territory_id:)
      .update_all(item_id: clone.id)
    # rubocop:enable Rails/SkipsModelValidations
  end

  # Un référent est rattaché à la fiche de chaque territoire de la famille où l'agent travaille.
  # Si l'agent ne travaille pas dans le territoire principal, il est retiré de la fiche d'origine.
  def move_referent_assignations!(family, clones, primary_territory_id)
    family_territory_ids = [primary_territory_id, *clones.keys]

    ReferentAssignation.where(user_id: family.map(&:id)).find_each do |assignation|
      agent_territory_ids = Organisation.joins(:agent_roles).where(agent_roles: { agent_id: assignation.agent_id }).distinct.pluck(:territory_id)
      target_territory_ids = agent_territory_ids & family_territory_ids
      next if target_territory_ids.empty? # agent hors des territoires de la famille : on ne touche à rien

      (target_territory_ids - [primary_territory_id]).each do |territory_id|
        ReferentAssignation.insert({ user_id: clones[territory_id][assignation.user_id].id, agent_id: assignation.agent_id }) # rubocop:disable Rails/SkipsModelValidations
        counters[:referent_assignations_copied] += 1
      end

      next if target_territory_ids.include?(primary_territory_id)

      ReferentAssignation.where(id: assignation.id).delete_all
      counters[:referent_assignations_removed] += 1
    end
  end

  def log(message)
    Rails.logger.info(message)
  end
end
