RSpec.describe Admin::RdvsController, type: :controller do
  let(:now) { Time.zone.parse("19/07/2019 15:00") }
  let!(:territory) { create(:territory) }
  let!(:organisation) { create(:organisation, territory:) }
  let!(:service) { create(:service) }
  let!(:agent) { create(:agent, basic_role_in_organisations: [organisation], service: service) }
  let!(:user) { create(:user, first_name: "Marie", last_name: "Denis") }
  let!(:motif) { create(:motif, name: "Suivi", organisation: organisation, service: service, color: "#1010FF") }
  let!(:motif_from_other_orga) { create(:motif, name: "Suivi", organisation: create(:organisation, territory:), service: service, color: "#1010FF") }
  let!(:other_service) { create(:service) }
  let!(:motif_from_other_service_without_rdv) { create(:motif, name: "Rencontre", organisation: organisation, service: other_service, color: "#1010FF") }
  let!(:motif_from_other_service_with_rdv_binome) { create(:motif, name: "Parcours", organisation: organisation, service: other_service, color: "#1010FF") }
  let!(:agent2) { create(:agent, basic_role_in_organisations: [organisation], service: other_service) }
  let!(:rdv_binome) { create(:rdv, motif: motif_from_other_service_with_rdv_binome, agents: [agent2, agent], users: [user], organisation: organisation) }

  before do
    travel_to(now)
    sign_in agent
  end

  describe "GET index" do
    let(:lieu) { create(:lieu, organisation: organisation, name: "MDS Orgeval") }

    it "respond success" do
      get(:index, params: { organisation_id: organisation.id, agent_id: agent.id, start: Time.zone.parse("20/07/2019 08:00"), end: Time.zone.parse("27/07/2019 09:00") })

      expect(response).to be_successful
    end

    it "assign RDVS" do
      rdv = create(:rdv, agents: [agent], organisation: organisation, motif: motif)
      get(:index, params: { organisation_id: organisation.id })

      expect(assigns(:rdvs)).to contain_exactly(rdv, rdv_binome)
    end

    it "filtre sur plusieurs statuts" do
      excused = create(:rdv, agents: [agent], organisation:, motif:, status: "excused", starts_at: 2.days.ago)
      create(:rdv, agents: [agent], organisation:, motif:, status: "seen", starts_at: 2.days.ago)
      get(:index, params: { organisation_id: organisation.id, status: %w[excused revoked] })

      expect(assigns(:rdvs)).to contain_exactly(excused)
    end

    it "accepte un statut seul (liens existants)" do
      get(:index, params: { organisation_id: organisation.id, status: "unknown_past" })

      expect(response).to be_successful
    end

    it "assign form" do
      get(:index, params: { organisation_id: organisation.id, agent_id: agent.id, start: Time.zone.parse("20/07/2019 08:00"), end: Time.zone.parse("27/07/2019 09:00") })

      expect(assigns(:form)).not_to be_nil
    end

    context "with invalid dates" do
      it "respond success" do
        get(:index, params: { organisation_id: organisation.id, agent_id: agent.id, start: "invalid_date", end: "__/__/____" })

        expect(response).to be_successful
      end
    end

    context "quand il y a plus de RDVs que la limite par page et que certains ont plusieurs agents" do
      it "rdvs_in_page contient le bon nombre de RDVs uniques : 10" do
        # Agent::RdvPolicy::Scope fait un INNER JOIN sur agents_rdvs, ce qui produit plusieurs lignes
        # par RDV quand celui-ci a plusieurs agents. Ce test s'assure qu'on dédoublonne correctement

        create_list(:rdv, 11, agents: [agent, agent2], organisation:, motif:)
        get :index, params: { organisation_id: organisation.id, per: 10 }
        expect(assigns(:rdvs_in_page).size).to eq(10)
        expect(assigns(:rdvs_in_page).map(&:id).uniq.size).to eq(10)
      end
    end
  end

  describe "GET #edit" do
    it "returns a success response" do
      rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
      get :edit, params: { organisation_id: organisation.id, id: rdv.to_param }
      expect(response).to be_successful
    end
  end

  describe "PUT #update" do
    context "with valid params" do
      render_views

      subject(:update_request) { put :update, params: params }

      let(:rdv) { create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation) }
      let(:lieu) { create(:lieu, organisation: organisation) }
      let(:starts_at) { 1.week.since }
      let(:params) do
        {
          organisation_id: organisation.id,
          id: rdv.to_param,
          rdv: {
            lieu_id: lieu.id,
            starts_at: starts_at,
            duration_in_min: 30,
          },
        }
      end

      before { stub_netsize_ok }

      it "updates the rdv and redirects to it" do
        expect { update_request }.to change { rdv.reload.lieu }.to(lieu)
        expect(update_request).to redirect_to(admin_organisation_rdv_path(organisation, rdv))
      end

      context "when the rdv is in the past" do
        let(:starts_at) { 1.week.ago }

        it "shows a benign error" do
          expect { update_request }.not_to change { rdv.reload.lieu }
          expect(response.body).to include("Ce rendez-vous a une date située dans le passé")
        end
      end
    end

    context "with invalid params" do
      it "returns a success response (i.e. to display the 'edit' template)" do
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
        new_attributes = { duration_in_min: -10 }
        put :update, params: { organisation_id: organisation.id, id: rdv.to_param, rdv: new_attributes }
        expect(response).to be_successful
        expect(response).to render_template(:edit)
      end

      it "does not change rdv" do
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
        new_attributes = { duration_in_min: -10 }
        expect do
          put :update, params: { organisation_id: organisation.id, id: rdv.to_param, rdv: new_attributes }
        end.not_to change(rdv, :duration_in_min)
      end
    end

    context "with single_use lieu" do
      it "does not create a new lieu" do
        lieu = create(:lieu, availability: :single_use)
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation, lieu: lieu)
        new_lieu_attributes = { name: lieu.name, address: lieu.address, latitude: lieu.latitude, longitude: lieu.longitude, id: lieu.id }
        new_attributes = { context: "RDV avec un changement de contexte", lieu_attributes: new_lieu_attributes }
        expect do
          put :update, params: { organisation_id: organisation.id, id: rdv.to_param, rdv: new_attributes }
        end.not_to change(Lieu, :count)
      end
    end

    context "when injecting the id of a user that isn't visible to the agent" do
      it "doesn't allow updating the RDV with this user" do
        user_from_other_territory = create(:user, organisations: [create(:organisation, territory: create(:territory))])
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
        new_attributes = { participations_attributes: { "0" => { user_id: user_from_other_territory.id } } }
        expect do
          put :update, params: { organisation_id: organisation.id, id: rdv.to_param, rdv: new_attributes }
        end.not_to change { rdv.reload.user_ids }
      end
    end

    context "when injecting the ID of an agent that is outside of the organisation (same territory)" do
      it "doesn't allow updating the RDV with this agent" do
        other_org_of_territory = create(:organisation, territory: organisation.territory)
        agent_from_other_org_of_my_territory = create(:agent, :with_territory_access_rights, basic_role_in_organisations: [other_org_of_territory])
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
        new_attributes = { agent_ids: [agent.id, agent_from_other_org_of_my_territory.id] }
        expect do
          put :update, params: { organisation_id: organisation.id, id: rdv.to_param, rdv: new_attributes }
        end.not_to change { rdv.reload.agent_ids }
      end
    end
  end

  describe "GET #show" do
    render_views

    let!(:now) { Time.zone.parse("2020-11-23 14h00") }
    let!(:rdv) { create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation) }

    before { travel_to(now) }

    it "returns a success response" do
      get :show, params: { organisation_id: organisation.id, id: rdv.id }
      expect(response).to be_successful
    end
  end

  describe "DELETE destroy" do
    context "regular agent" do
      it "does not destroy rdv" do
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)

        delete :destroy, params: { organisation_id: organisation.id, id: rdv.id }
        expect(response).not_to be_successful
      end
    end

    context "admin agent" do
      let(:rdv) { create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation) }
      let(:agent) { create(:agent, admin_role_in_organisations: [organisation], service: service) }

      before { create(:rdv_plan, rdv:) }

      it "destroy rdv" do
        expect do
          delete :destroy, params: { organisation_id: organisation.id, id: rdv.id }
        end.to change(Rdv, :count).by(-1)
      end
    end

    context "existing receipts" do
      let(:agent) { create(:agent, admin_role_in_organisations: [organisation], service: service) }

      it "does not destroy rdv" do
        rdv = create(:rdv, motif: motif, agents: [agent], users: [user], organisation: organisation)
        create(:receipt, rdv: rdv)

        delete :destroy, params: { organisation_id: organisation.id, id: rdv.id }
        expect(response).not_to be_successful
      end
    end
  end

  describe "POST #export" do
    it "redirect to index" do
      post :export, params: { organisation_id: organisation.id }
      expect(response).to redirect_to(admin_organisation_rdvs_path)
    end

    it "sends export email" do
      params = {
        start: nil,
        end: nil,
        organisation_id: organisation.id.to_s,
        agent_id: "",
        user_id: "",
        lieu_ids: [""],
        motif_ids: [""],
        status: "",
        scoped_organisation_ids: [organisation.id.to_s],
      }

      expect do
        post :export, params: { organisation_id: organisation.id }.merge(params)
      end.to have_enqueued_job(RdvsExportJob).with(agent: agent, organisation_ids: [organisation.id], options: params.stringify_keys)
    end

    context "when passing scoped_organisation_id param to which agent not belong" do
      it "does not enqueue e-mail" do
        other_organisation = create(:organisation)
        params = {
          organisation_id: organisation.id,
          scoped_organisation_id: [other_organisation.id],
        }

        expect do
          post :export, params: params
        end.not_to have_enqueued_mail

        expect(response).to have_http_status(:redirect) # Pundit redirects when authorization fails
      end
    end
  end

  describe "POST #participations_export" do
    it "redirect to index" do
      post :participations_export, params: { organisation_id: organisation.id }
      expect(response).to redirect_to(admin_organisation_rdvs_path)
    end

    it "sends export email" do
      params = {
        start: nil,
        end: nil,
        organisation_id: organisation.id.to_s,
        agent_id: "",
        user_id: "",
        status: "",
        motif_ids: [""],
        lieu_ids: [""],
        scoped_organisation_ids: [""],
      }

      expect do
        post :participations_export, params: { organisation_id: organisation.id }.merge(params)
      end.to have_enqueued_job(ParticipationsExportJob).with(agent: agent, organisation_ids: [organisation.id], options: params.stringify_keys)
    end

    context "when passing scoped_organisation_id param to which agent not belong" do
      it "does not enqueue e-mail" do
        other_organisation = create(:organisation)
        params = {
          organisation_id: organisation.id,
          scoped_organisation_id: [other_organisation.id],
        }

        expect do
          post :participations_export, params: params
        end.not_to have_enqueued_mail

        expect(response).to have_http_status(:redirect) # Pundit redirects when authorization fails
      end
    end
  end
end
