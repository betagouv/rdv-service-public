RSpec.describe "RDV API" do
  let!(:oauth_token) do
    create(:access_token, resource_owner_id: agent.id, application:)
  end
  let(:headers) do
    {
      "Content-Type": "application/json",
      Authorization: "Bearer #{oauth_token.plaintext_token}",
    }
  end
  let(:application) { create(:oauth_application) }
  let(:agent) { create(:agent, basic_role_in_organisations: [organisation], service: service) }
  let(:organisation) { create(:organisation) }
  let(:service) { create(:service) }

  describe "#index" do
    let(:motif) { create(:motif, organisation: organisation, service: service) }

    let(:other_agent) { create(:agent, basic_role_in_organisations: [organisation], service: service) }
    let(:user) { create(:user) }
    let(:other_user) { create(:user) }

    let!(:rdv_with_user_and_agent) { create(:rdv, organisation: organisation, motif: motif, users: [user], agents: [agent]) }
    let!(:rdv_with_user_and_other_agent) { create(:rdv, organisation: organisation, motif: motif, users: [user], agents: [other_agent]) }

    let!(:rdv_with_other_user_and_agent) { create(:rdv, organisation: organisation, motif: motif, users: [other_user], agents: [agent]) }
    let!(:rdv_with_other_user_and_other_agent) { create(:rdv, organisation: organisation, motif: motif, users: [other_user], agents: [other_agent]) }

    let!(:cancelled_rdv) { create(:rdv, organisation:, motif:, agents: [agent], status: :excused) }

    it "filters by agent and user id" do
      get "/api/v1/rdvs", headers: headers, params: { user_id: user.id, agent_id: agent.id }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 1
      expect(parsed_response_body["rdvs"].first["id"]).to eq rdv_with_user_and_agent.id
    end

    it "filters by user external_id" do
      create(:external_reference, item: user, oauth_application: application, external_id: "123AB")

      get "/api/v1/rdvs", headers: headers, params: { user_external_id: "123AB" }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 2

      response_ids = [
        parsed_response_body["rdvs"].first["id"],
        parsed_response_body["rdvs"].second["id"],
      ]

      expect(response_ids).to contain_exactly(rdv_with_user_and_agent.id, rdv_with_user_and_other_agent.id)
    end

    it "allows filtering by agent and restricting the included fields" do
      get "/api/v1/rdvs", headers: headers, params: { agent_id: agent.id, include: [:agents] }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 3
    end

    it "allows filtering by agent even if they are not in the included fields" do
      get "/api/v1/rdvs", headers: headers, params: { agent_id: agent.id, include: [:motif] }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 3
    end

    it "filters by id when passing an array" do
      get "/api/v1/rdvs", headers: headers, params: { id: [rdv_with_user_and_other_agent.id, rdv_with_other_user_and_agent.id] }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 2

      response_ids = [
        parsed_response_body["rdvs"].first["id"],
        parsed_response_body["rdvs"].second["id"],
      ]

      expect(response_ids).to contain_exactly(rdv_with_user_and_other_agent.id, rdv_with_other_user_and_agent.id)
    end

    it "filters by id with only one value" do
      get "/api/v1/rdvs", headers: headers, params: { id: rdv_with_user_and_agent.id }, as: :json
      expect(parsed_response_body["rdvs"].count).to eq 1
      expect(parsed_response_body["rdvs"].first["id"]).to eq rdv_with_user_and_agent.id
    end

    it "filters by statuses" do
      get "/api/v1/rdvs", headers: headers, params: { status: "excused" }, as: :json

      expect(parsed_response_body["rdvs"].count).to eq 1
      expect(parsed_response_body["rdvs"].first["id"]).to eq cancelled_rdv.id
    end

    describe "selecting which associations are loaded" do
      it "charge les motifs sans requête par RDV même quand le motif est absent de la réponse" do
        other_motif = create(:motif, organisation:, service:)
        other_rdv = create(:rdv, organisation:, motif: other_motif, agents: [agent], users: [user])
        ids = [rdv_with_user_and_agent.id, other_rdv.id]

        motif_loads = 0
        count_motif_loads = ->(event) { motif_loads += 1 if event.payload[:name] == "Motif Load" && !event.payload[:cached] }
        ActiveSupport::Notifications.subscribed(count_motif_loads, "sql.active_record") do
          get "/api/v1/rdvs", headers:, params: { id: ids, include: %w[agents] }
        end

        rdvs = parsed_response_body["rdvs"]
        expect(rdvs.pluck("id")).to eq(ids)
        expect(rdvs).to all(include("agents"))
        rdvs.each { |rdv| expect(rdv).not_to have_key("motif") }
        expect(motif_loads).to be <= 1
      end

      it "makes the api response smaller" do
        get "/api/v1/rdvs", headers: headers, params: { include: %w[lieu motif agents] }
        rdv = parsed_response_body["rdvs"].first

        expect(rdv["agents"]).to be_present
        expect(rdv["lieu"]).to be_present
        expect(rdv["motif"]).to be_present

        expect(rdv).not_to have_key("organisation")
        expect(rdv).not_to have_key("users")
        expect(rdv).not_to have_key("participations")
      end

      it "supports a comma separated string syntax" do
        get "/api/v1/rdvs", headers: headers, params: { include: "lieu,motif,agents" }
        rdv = parsed_response_body["rdvs"].first

        expect(rdv["agents"]).to be_present
        expect(rdv["lieu"]).to be_present
        expect(rdv["motif"]).to be_present

        expect(rdv).not_to have_key("organisation")
        expect(rdv).not_to have_key("users")
        expect(rdv).not_to have_key("participations")
      end

      it "also works when filtering by user_id" do
        get "/api/v1/rdvs", headers: headers, params: { include: %w[lieu motif agents], user_id: user.id }

        rdv = parsed_response_body["rdvs"].first
        expect(rdv["agents"]).to be_present
        expect(rdv).not_to have_key("organisation")
      end
    end

    context "quand un RDV a plusieurs agents assignés" do
      let!(:rdv_with_two_agents) { create(:rdv, organisation: organisation, motif: motif, users: [user], agents: [agent, other_agent]) }

      it "n'apparaît pas en double et ne fausse pas total_count/total_pages (INNER JOIN vers agents_rdvs)" do
        stub_const("Api::V1::BaseController::PAGINATE_PER", 2)
        rdv_ids = []
        get "/api/v1/rdvs", headers: headers, as: :json
        expect(parsed_response_body["meta"]["total_count"]).to eq 6
        expect(parsed_response_body["meta"]["total_pages"]).to eq 3
        rdv_ids += parsed_response_body["rdvs"].pluck("id")
        get "/api/v1/rdvs", headers: headers, params: { page: 2 }, as: :json
        rdv_ids += parsed_response_body["rdvs"].pluck("id")
        get "/api/v1/rdvs", headers: headers, params: { page: 3 }, as: :json
        rdv_ids += parsed_response_body["rdvs"].pluck("id")
        expect(rdv_ids.count).to eq(6)
        expect(rdv_ids.uniq.count).to eq(6)
        expect(rdv_ids).to include(rdv_with_two_agents.id)
      end
    end

    describe "utilise la bonne timezone" do
      context "lorsque la timezone de l'organisation est la timezone par défaut (Europe/Paris)" do
        it "utilise la timezone de l'instance" do
          get "/api/v1/rdvs", headers: headers, params: { user_id: user.id, agent_id: agent.id }, as: :json
          expect(parsed_response_body["rdvs"].first["starts_at"]).to eq rdv_with_user_and_agent.starts_at.to_s
          expect(parsed_response_body["rdvs"].first["ends_at"]).to eq rdv_with_user_and_agent.ends_at.to_s
          expect(parsed_response_body["rdvs"].first["time_zone"]).to eq "Europe/Paris"
        end
      end

      context "lorsque la timezone de l'organisation est définie" do
        let(:organisation) { create(:organisation, time_zone: "America/Guadeloupe") }
        let!(:rdv_with_user_and_agent) do
          create(:rdv, organisation: organisation, motif: motif, users: [user], agents: [agent],
                       starts_at: Time.zone.parse("2025-01-15 10:00:00"))
        end

        it "utilise la timezone de l'organisation" do
          get "/api/v1/rdvs", headers: headers, params: { user_id: user.id, agent_id: agent.id }, as: :json
          expect(parsed_response_body["rdvs"].first["starts_at"]).to eq "2025-01-15 10:00:00 -0400"
          expect(parsed_response_body["rdvs"].first["ends_at"]).to eq "2025-01-15 10:45:00 -0400"
          expect(parsed_response_body["rdvs"].first["time_zone"]).to eq "America/Guadeloupe"
        end
      end
    end
  end

  describe "#create" do
    context "pour une migration inter-instance d'un rendez-vous pris par un usager" do
      let(:user_on_old_instance) { create(:user, organisations: [organisation_on_old_instance]) }
      let!(:rdv_on_old_instance) do
        create(:rdv, agents: [agent_on_old_instance], motif: motif_on_old_instance,
                     users: [user_on_old_instance], starts_at: 2.weeks.ago, created_by: user_on_old_instance,
                     lieu: lieu_on_old_instance, organisation: instance_export.source_organisation)
      end

      let(:motif_on_old_instance) { create(:motif, organisation: organisation_on_old_instance) }

      let(:lieu_on_old_instance) { create(:lieu, organisation: organisation_on_old_instance) }

      let(:agent_on_old_instance) { agent } # La contrainte d'unicité sur agents.email et le fait que l'email soit utilisé des les params de la requête nous oblige à réutiliser le même agent ici

      let(:organisation_on_old_instance) { create(:organisation) }
      let(:instance_export) { create(:instance_export, source_organisation: organisation_on_old_instance, agent: agent_on_old_instance) }

      # On crée les données qui auraient été créées par les premiers jobs
      let(:motif_on_new_instance) { create(:motif, organisation:, service: service) }
      let!(:motif_external_reference) { create(:external_reference, item: motif_on_new_instance, external_id: motif_on_old_instance.id, oauth_application: application) }

      let(:lieu_on_new_instance) { create(:lieu, organisation:) }
      let!(:lieu_external_reference) { create(:external_reference, item: lieu_on_new_instance, external_id: lieu_on_old_instance.id, oauth_application: application) }

      let(:user_on_new_instance) { create(:user, organisations: [organisation]) }
      let!(:user_external_reference) { create(:external_reference, item: user_on_new_instance, external_id: user_on_old_instance.id, oauth_application: application) }

      let(:request_params) do
        request_params = nil
        allow_any_instance_of(RdvServicePublicApiClient).to receive(:post) do |_object, _path, params| # rubocop:disable RSpec/AnyInstance
          request_params = params
        end

        # On démarre le test depuis le job qui fait la synchronisation pour vérifier que la sérialisation marche bien avec le controller
        # On exécute le job afin que sa requête API soit enregistrée dans request_params par le block ci-dessus.
        InstanceExports::CopyPlanningJob::CopyRdvJob.new.perform(instance_export.id, rdv_on_old_instance.id, Domain::RDV_AIDE_NUMERIQUE.id)
        request_params
      end

      it "sends all the information to the new instance" do
        expect do
          post "/api/v1/rdvs", headers:, params: request_params, as: :json
        end.to change(Rdv, :count).by(1)

        expect(Rdv.last.created_by).to eq user_on_new_instance
      end

      context "quand l'agent du rendez-vous a été supprimé" do
        let(:other_agent_on_old_instance) { create(:agent, basic_role_in_organisations: [instance_export.source_organisation]) }

        let!(:rdv_on_old_instance) do
          create(:rdv, agents: [other_agent_on_old_instance], motif: motif_on_old_instance,
                       users: [user_on_old_instance], starts_at: 2.weeks.ago, created_by: user_on_old_instance,
                       lieu: lieu_on_old_instance, organisation: instance_export.source_organisation)
        end

        before { AgentRemoval.new(other_agent_on_old_instance, instance_export.source_organisation).remove! }

        it "crée le rendez-vous avec un agent supprimé" do
          # On génère les params, puis on supprime les données pour simuler le fait d'être sur une autre instance
          params = request_params

          rdv_on_old_instance.destroy
          other_agent_on_old_instance.delete

          expect { post("/api/v1/rdvs", headers:, params:, as: :json) }.to change(Rdv, :count).by(1)

          created_rdv = Rdv.last
          expect(created_rdv.agents.first.deleted_at).to be_present
          expect(created_rdv.created_by).to eq user_on_new_instance
        end
      end
    end

    it "returns a JSON response and warns sentry in case of unexpected error" do
      allow(Rdv).to receive(:new).and_raise("boom")
      post "/api/v1/rdvs", headers:, params: {}, as: :json

      expect(response.parsed_body["errors"]).to include("Unexpected internal error")
      expect(sentry_events.last.exception.values.first.value).to eq("boom (RuntimeError)")
    end
  end
end
