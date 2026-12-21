RSpec.describe Anonymizer do
  describe "#anonymize_record!" do
    context "prescripteur" do
      let!(:prescripteur) { create(:prescripteur, first_name: "jean", last_name: "jacques") }

      it "anonymizes first and last name" do
        described_class.anonymize_record!(prescripteur)
        expect(prescripteur.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(prescripteur.reload.email).to eq "email_anonymise_#{prescripteur.id}@exemple.fr"
      end
    end

    context "user" do
      let!(:user) { create(:user, email: "user@example.com", first_name: "jean", last_name: "jacques", franceconnect_openid_sub: "12345") }

      it "anonymizes first and last name and email" do
        described_class.anonymize_record!(user)
        expect(user.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(user.reload.email).to eq "email_anonymise_#{user.id}@exemple.fr"
      end

      it "anonymizes unique franceconnect_openid_sub" do
        expect { described_class.anonymize_record!(user) }.to change { user.reload.franceconnect_openid_sub }.from("12345").to("[valeur unique anonymisée #{user.id}]")
      end
    end

    context "user without email" do
      let(:user) { create(:user, email: nil) }

      it "doesn't overwrite null values, so that we can still get information from them" do
        described_class.anonymize_record!(user)
        expect(user.reload.email).to be_nil
      end
    end

    context "agent" do
      let!(:agent) { create(:agent, email: "agent@example.com", first_name: "jean", last_name: "jacques") }

      it "anonymizes first and last name and email" do
        described_class.anonymize_record!(agent)
        expect(agent.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(agent.reload.email).to eq "email_anonymise_#{agent.id}@exemple.fr"
      end
    end

    context "absence" do
      let!(:absence) { create(:absence, title: "rdv perso avec mon médecin") }

      it "anonymizes title" do
        described_class.anonymize_record!(absence)
        expect(absence.reload.title).to match %([valeur unique anonymisée \\d+])
      end
    end

    context "organisation" do
      let!(:organisation) { create(:organisation, email: "email_perso_de_cnfs_alors_que_ce_champs_est_prevu_pour_une_adresse_mail_generique@example") }

      it "anonymizes email" do
        described_class.anonymize_record!(organisation)
        expect(organisation.reload.email).to eq "email_anonymise_#{organisation.id}@exemple.fr"
      end
    end

    context "super_admin" do
      let!(:super_admin) { create(:super_admin, email: "admin@example.com", first_name: "Francis", last_name: "Factice") }

      it "anonymizes email" do
        described_class.anonymize_record!(super_admin)
        expect(super_admin.reload.email).to eq "email_anonymise_#{super_admin.id}@exemple.fr"
      end
    end

    context "lieu" do
      let!(:lieu) { create(:lieu, phone_number: "06 11 22 33 44", phone_number_formatted: "+33611223344") }

      it "anonymizes phone number" do
        described_class.anonymize_record!(lieu)
        expect(lieu.reload.phone_number).to match %([valeur unique anonymisée \\d+])
      end
    end

    context "rdv with context" do
      let!(:rdv) { create(:rdv, context: "Des infos sensisbles sur le rdv") }
      let!(:other_rdv) { create(:rdv, context: "Un autre RDV") }

      it "anonymise le contexte chiffré" do
        described_class.anonymize_record!(rdv)
        expect(rdv.reload.context).to eq("[valeur anonymisée]")
        expect(other_rdv.reload.context).to eq "Un autre RDV"
      end
    end

    context "rdv with blank context" do
      let!(:rdv) { create(:rdv, context: "") }

      it "anonymise aussi une chaîne vide (pas de distinction vide/null possible en chiffré)" do
        described_class.anonymize_record!(rdv)
        expect(rdv.reload.context).to eq("[valeur anonymisée]")
      end
    end

    context "rdv with nil context" do
      let!(:rdv) { create(:rdv, context: nil) }

      it "doesn't overwrite null values" do
        described_class.anonymize_record!(rdv)
        expect(rdv.reload.context).to be_nil
      end
    end

    context "paper trail version (truncated table)" do
      let!(:version) { create(:rdv).versions.last }
      let!(:other_version) { create(:rdv).versions.last }

      it "raises" do
        expect { described_class.anonymize_record!(version) }.to raise_error(Anonymizer::PartialTableTruncate)
      end
    end
  end

  describe "#anonymize_records!" do
    context "users" do
      let!(:user1) { create(:user, email: "user@example.com", first_name: "jean", last_name: "jacques", franceconnect_openid_sub: "12345") }
      let!(:user2) { create(:user, email: "user2@example.com", first_name: "marco", last_name: "polo", franceconnect_openid_sub: "67890") }
      let!(:user_without_email) { create(:user, email: nil) }

      it "anonymizes the correct columns" do
        described_class.anonymize_records!("users")
        expect(user1.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(user2.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(user_without_email.reload.full_name).to match %([valeur unique anonymisée \\d+] [VALEUR UNIQUE ANONYMISÉE \\d+])
        expect(user1.reload.email).to eq "email_anonymise_#{user1.id}@exemple.fr"
        expect(user2.reload.email).to eq "email_anonymise_#{user2.id}@exemple.fr"
        expect(user_without_email.reload.email).to be_nil
        expect(user1.reload.franceconnect_openid_sub).to eq "[valeur unique anonymisée #{user1.id}]"
        expect(user2.reload.franceconnect_openid_sub).to eq "[valeur unique anonymisée #{user2.id}]"
      end
    end

    context "rdvs (scope = all)" do
      let!(:rdv_with_context) { create(:rdv, context: "Des infos sensisbles sur le rdv") }
      let!(:rdv_with_blank_context) { create(:rdv, context: "") }
      let!(:rdv_with_nil_context) { create(:rdv, context: nil) }

      it "anonymise correctement" do
        described_class.anonymize_records!("rdvs")
        expect(rdv_with_context.reload.context).to eq("[valeur anonymisée]")
        expect(rdv_with_blank_context.reload.context).to eq("[valeur anonymisée]")
        expect(rdv_with_nil_context.reload.context).to be_nil
      end
    end

    context "rdvs (scope = rdvs created before 2021)" do
      let!(:rdvs2020) { create_list(:rdv, 2, created_at: Date.new(2020, 3, 4), context: "Des infos sensibles sur le rdv") }
      let!(:rdvs2021) { create_list(:rdv, 2, created_at: Date.new(2021, 3, 4), context: "Des infos sensibles sur le rdv") }

      it "n’anonymise que ceux de 2020" do
        described_class.anonymize_records!("rdvs", scope: Rdv.arel_table[:created_at].lt(Date.new(2021, 1, 1)))
        contexts2020 = Rdv.where("extract(year from created_at) = 2020").pluck(:context)
        expect(contexts2020).to all(eq("[valeur anonymisée]"))
        expect(Rdv.where("extract(year from created_at) = 2021").pluck(:context).uniq).to eq ["Des infos sensibles sur le rdv"]
      end
    end

    context "webhook_endpoints (colonne secret chiffrée et non nullable)" do
      let!(:webhook_endpoint) { create(:webhook_endpoint, :bypassing_host_validation, secret: "un secret") }

      it "anonymise le secret en écrivant une valeur chiffrée" do
        described_class.anonymize_records!("webhook_endpoints")
        expect(webhook_endpoint.reload.secret).to eq("[valeur anonymisée]")
      end
    end

    context "paper trail version (truncated table)" do
      before do
        travel_to(Date.new(2020, 6, 6)) { create(:rdv) }
        travel_to(Date.new(2020, 6, 6)) { create(:rdv) }
        travel_to(Date.new(2021, 6, 6)) { create(:rdv) }
        travel_to(Date.new(2021, 6, 6)) { create(:rdv) }
      end

      context "anonymize all (scope = all)" do
        it "truncates all versions" do
          expect(PaperTrail::Version.count).to be > 4
          described_class.anonymize_records!("versions")
          expect(PaperTrail::Version.count).to eq 0
        end
      end

      context "anonymize only 2020 versions (partial scope)" do
        it "raises" do
          expect { described_class.anonymize_records!("versions", scope: PaperTrail::Version.arel_table[:created_at].lteq(Date.new(2020, 12, 12))) }.to raise_error(Anonymizer::PartialTableTruncate)
        end
      end
    end
  end

  # this spec will fail when we update RDVSP schema but forget to update anonymizer config
  describe "exhaustivity" do
    it "should be exhaustive" do
      errors = described_class.exhaustivity_errors
      expect(errors).to eq([]), errors.join("\n")
    end
  end

  describe "colonnes obsolètes" do
    it "ne référence pas de colonnes qui n'existent plus en base de données" do
      stale_columns = described_class.default_config.table_configs.reject(&:truncated?).flat_map do |table_config|
        table_config.non_existent_columns(described_class.db_connection).map { "#{table_config.table_name}.#{_1}" }
      end

      expect(stale_columns).to eq([]), "Colonnes obsolètes dans la config anonymizer (supprimées de la base) :\n#{stale_columns.join("\n")}"
    end
  end
end
