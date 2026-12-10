# Ces specs couvrent les cas où le formulaire d'édition des droits d'accès (spec/features/territory_admins/agents/
# territory_admin_can_manage_agents_access_rights_spec.rb) désactive le champ concerné : impossible de les tester
# en visitant la page, on envoie donc directement la requête.

RSpec.describe "Update agent territorial access rights, cases the form doesn't allow" do
  let(:territory) { create(:territory) }
  let(:organisation) { create(:organisation, territory: territory) }
  let(:target_agent) { create(:agent, basic_role_in_organisations: [organisation]) }

  before { sign_in current_agent }

  context "when the agent can only manage teams in the current territory" do
    let(:current_agent) { create(:agent) }

    before do
      create(:agent_territorial_access_right, agent: current_agent, territory:, allow_to_manage_teams: true)
      create(:agent_territorial_access_right, agent: target_agent, territory:, allow_to_manage_teams: false)
    end

    it "doesn't allow making an agent a territorial admin" do
      patch admin_territory_agent_territorial_access_right_path(territory_id: territory.id, id: target_agent.id),
            params: { agent_territorial_access_right: { territory_admin: "1" } }

      expect(target_agent.reload.territorial_admin_in?(territory)).to be false
    end

    it "doesn't allow editing another agent's specific rights" do
      patch admin_territory_agent_territorial_access_right_path(territory_id: territory.id, id: target_agent.id),
            params: { agent_territorial_access_right: { allow_to_manage_teams: "1" } }

      expect(target_agent.reload.access_rights_for_territory(territory).allow_to_manage_teams?).to be false
    end
  end

  context "when the agent only has allow_to_manage_access_rights in the current territory" do
    let(:current_agent) { create(:agent) }

    before do
      create(:agent_territorial_access_right, agent: current_agent, territory: territory, allow_to_manage_access_rights: true)
      create(:agent_territorial_access_right, agent: target_agent, territory: territory)
    end

    it "silently ignores an attempt to grant territory_admin" do
      patch admin_territory_agent_territorial_access_right_path(territory_id: territory.id, id: target_agent.id),
            params: { agent_territorial_access_right: { territory_admin: "1" } }

      expect(target_agent.reload.territorial_admin_in?(territory)).to be false
    end
  end

  context "when the agent is territory admin" do
    let(:current_agent) { create(:agent, admin_in_territories: [territory]) }

    before do
      create(:agent_territorial_access_right, agent: target_agent, territory: territory)
    end

    it "silently ignores the 3 specific rights submitted alongside territory_admin" do
      patch admin_territory_agent_territorial_access_right_path(territory_id: territory.id, id: target_agent.id),
            params: { agent_territorial_access_right: { territory_admin: "1", allow_to_manage_teams: "1" } }

      target_agent.reload
      expect(target_agent.territorial_admin_in?(territory)).to be true
      expect(target_agent.access_rights_for_territory(territory)&.allow_to_manage_teams?).to be_falsey
    end
  end

  context "quand l'agent est admin de territoire" do
    let(:current_agent) { create(:agent, admin_in_territories: [territory]) }
    let(:other_agent) { create(:agent, basic_role_in_organisations: [organisation]).tap { _1.agent_territorial_access_rights.create!(territory:, territory_admin: false) } }

    before { stub_const("AgentSensitiveAccountCalculator::SENSITIVE_RDV_THRESHOLD", 2) }

    it "marque immédiatement l'agent comme sensible, sans attendre le job quotidien" do
      create_list(:rdv, 3, organisation: organisation)

      patch admin_territory_agent_territorial_access_right_path(territory_id: territory.id, id: other_agent.id), params: { agent_territorial_access_right: { territory_admin: "1" } }

      expect(other_agent.reload.admin_territories).not_to be_empty
      expect(other_agent.sensitive_account).to be true
    end
  end

  describe "edge cases de sécurité" do
    let(:other_territory) { create(:territory) }
    let(:other_organisation) { create(:organisation, territory: other_territory) }
    let(:current_agent) do
      create(:agent).tap do |agent|
        create(:agent_territorial_access_right, :territory_admin, agent:, territory:,
                                                                  allow_to_manage_teams: true, allow_to_manage_access_rights: true, allow_to_invite_agents: true)
      end
    end
    let!(:other_target) do
      create(:agent, basic_role_in_organisations: [other_organisation]).tap do |agent|
        create(:agent_territorial_access_right, agent:, territory: other_territory)
      end
    end

    it "refuse de modifier les droits d'un agent via un espace où l'agent courant n'a aucun droit" do
      expect do
        update_rights(other_target, { territory_admin: "1", allow_to_manage_teams: "1" }, in_territory: other_territory)
      end.not_to(change { rights_of(other_target, other_territory) })
      expect(response).to redirect_to(authenticated_agent_root_url)
    end

    it "répond 404 pour un agent d'un autre espace, sans lui créer de droits dans l'espace courant" do
      all_rights = -> { AgentTerritorialAccessRight.order(:id).map(&:attributes) }
      before_request = all_rights.call

      # RecordNotFound est rendu en 404 en production
      expect { update_rights(other_target, { territory_admin: "1", allow_to_manage_teams: "1" }) }.to raise_error(ActiveRecord::RecordNotFound)
      expect(all_rights.call).to eq(before_request)
    end

    it "ignore les agent_id, territory_id et id envoyés en paramètres" do
      target_rights = create(:agent_territorial_access_right, agent: target_agent, territory:)
      other_rights = other_target.access_rights_for_territory(other_territory)

      expect do
        update_rights(target_agent, { allow_to_manage_teams: "1", agent_id: other_target.id, territory_id: other_territory.id, id: other_rights.id })
      end.not_to(change { other_rights.reload.attributes })
      expect(target_rights.reload).to have_attributes(agent_id: target_agent.id, territory_id: territory.id, allow_to_manage_teams: true)
    end
  end

  describe "agents sans droit suffisant" do
    let(:current_agent) { create(:agent, basic_role_in_organisations: [organisation]) }
    let(:all_rights) { { territory_admin: "1", allow_to_manage_teams: "1", allow_to_manage_access_rights: "1", allow_to_invite_agents: "1" } }

    before { create(:agent_territorial_access_right, agent: target_agent, territory:) }

    {
      "aucun droit" => {},
      "uniquement allow_to_invite_agents" => { allow_to_invite_agents: true },
      "uniquement allow_to_manage_teams" => { allow_to_manage_teams: true },
    }.each do |description, rights|
      it "refuse la modification (#{description}), sur autrui comme sur soi-même" do
        create(:agent_territorial_access_right, agent: current_agent, territory:, **rights)

        [target_agent, current_agent].each do |agent|
          expect { update_rights(agent, all_rights) }.not_to(change { rights_of(agent) })
          expect(response).to have_http_status(:redirect)
          expect(flash[:success]).to be_nil
          expect(flash[:error]).to be_present
        end
      end
    end

    it "refuse la modification à un agent admin d'un autre espace seulement" do
      create(:agent_territorial_access_right, :territory_admin, agent: current_agent, territory: create(:territory), allow_to_manage_access_rights: true)

      expect { update_rights(target_agent, all_rights) }.not_to(change { rights_of(target_agent) })
      expect(flash[:error]).to be_present
    end

    it "refuse la modification à un visiteur non connecté" do
      logout

      expect { update_rights(target_agent, all_rights) }.not_to(change { rights_of(target_agent) })
      expect(response).to have_http_status(:redirect)
    end
  end

  describe "retrait du statut d'admin d'espace" do
    let(:current_agent) { create(:agent) }

    it "est ignoré pour un agent qui n'a que allow_to_manage_access_rights" do
      create(:agent_territorial_access_right, agent: current_agent, territory:, allow_to_manage_access_rights: true)
      create(:agent_territorial_access_right, :territory_admin, agent: target_agent, territory:)
      create(:agent, admin_in_territories: [territory]) # pour que la cible ne soit pas le dernier admin

      expect { update_rights(target_agent, { territory_admin: "0" }) }.not_to(change { rights_of(target_agent) })
    end

    it "est refusé pour le dernier admin, et aucun autre champ n'est enregistré" do
      create(:agent_territorial_access_right, :territory_admin, agent: current_agent, territory:, allow_to_manage_access_rights: true)

      expect { update_rights(current_agent, { territory_admin: "0", allow_to_manage_teams: "1" }) }.not_to(change { rights_of(current_agent) })
      expect(flash[:error]).to include("au moins un agent responsable")
    end
  end

  def update_rights(agent, attributes, in_territory: territory)
    patch admin_territory_agent_territorial_access_right_path(territory_id: in_territory.id, id: agent.id),
          params: { agent_territorial_access_right: attributes }
  end

  def rights_of(agent, in_territory = territory)
    AgentTerritorialAccessRight.find_by!(agent:, territory: in_territory)
      .slice(:territory_admin, :allow_to_manage_teams, :allow_to_manage_access_rights, :allow_to_invite_agents)
  end
end
