require "rails_helper"

RSpec.describe SplitUsersByTerritoryService do
  subject(:perform) { described_class.perform_with }

  let!(:territory1) { create(:territory) }
  let!(:territory2) { create(:territory) }
  let!(:organisation1) { create(:organisation, territory: territory1) }
  let!(:organisation2) { create(:organisation, territory: territory2) }

  def territories_of(user)
    user.reload.organisations.map(&:territory).uniq
  end

  def version_of(user, territory)
    User.joins(:organisations).where(organisations: { territory: }).find_by(first_name: user.first_name, last_name: user.last_name)
  end

  context "quand l'usager n'est que dans un territoire" do
    let!(:user) { create(:user, organisations: [organisation1, create(:organisation, territory: territory1)]) }

    it "ne fait rien" do
      expect { perform }.not_to change(User, :count)
    end
  end

  context "quand un usager est dans deux territoires" do
    let!(:user) do
      create(:user, :using_france_connect, organisations: [organisation1, organisation2], rdv_invitation_token: "ABCD1234", created_at: 2.years.ago)
    end
    let!(:rdv1) { create(:rdv, organisation: organisation1, users: [user], starts_at: 2.days.ago) }
    let!(:rdv2) { create(:rdv, organisation: organisation2, users: [user], starts_at: 10.days.ago) }
    let!(:annotation1) { create(:annotation, user:, territory: territory1) }
    let!(:annotation2) { create(:annotation, user:, territory: territory2) }

    it "garde l'usager d'origine dans le territoire de son RDV le plus récent et crée une copie dans l'autre" do
      expect { perform }.to change(User, :count).by(1)

      clone = User.last
      expect(territories_of(user)).to eq([territory1])
      expect(territories_of(clone)).to eq([territory2])

      expect(clone.attributes.slice("first_name", "last_name", "email", "phone_number", "birth_date", "address"))
        .to eq(user.attributes.slice("first_name", "last_name", "email", "phone_number", "birth_date", "address"))
      expect(clone.created_at).to be_within(1.second).of(user.created_at)
      expect(clone.franceconnect_openid_sub).to be_nil
      expect(clone.rdv_invitation_token).to be_nil
      expect(user.reload.franceconnect_openid_sub).to eq("fake_sub")

      expect(rdv1.reload.users).to eq([user])
      expect(rdv2.reload.users).to eq([clone])
      expect(annotation1.reload.user).to eq(user)
      expect(annotation2.reload.user).to eq(clone)
    end

    it "est idempotent" do
      perform
      expect { described_class.perform_with }.not_to change(User, :count)
    end

    it "ne modifie rien en dry run" do
      expect { described_class.perform_with(dry_run: true) }.not_to change(User, :count)
      expect(territories_of(user)).to contain_exactly(territory1, territory2)
    end
  end

  context "avec un responsable et ses proches" do
    let!(:responsible) { create(:user, organisations: [organisation1, organisation2]) }
    let!(:relative_both) { create(:user, :relative, responsible:, organisations: [organisation1, organisation2]) }
    let!(:relative_only_in_territory2) { create(:user, :relative, responsible:) }
    let!(:rdv) { create(:rdv, organisation: organisation2, users: [relative_only_in_territory2]) }

    before do
      # le callback set_organisation_ids_from_responsible a ajouté les organisations du responsable
      UserProfile.where(user: relative_only_in_territory2, organisation: organisation1).delete_all
    end

    it "duplique toute la famille dans chaque territoire" do
      expect { perform }.to change(User, :count).by(3)

      # le rdv le plus récent est dans le territoire 2 : la famille d'origine y reste
      expect(territories_of(responsible)).to eq([territory2])
      expect(territories_of(relative_both)).to eq([territory2])
      expect(territories_of(relative_only_in_territory2)).to eq([territory2])
      expect(responsible.reload.relatives).to contain_exactly(relative_both, relative_only_in_territory2)

      responsible_clone = version_of(responsible, territory1)
      expect(responsible_clone).not_to eq(responsible)
      expect(responsible_clone.responsible).to be_nil
      expect(responsible_clone.relatives.size).to eq(2)
      expect(responsible_clone.relatives.map(&:first_name))
        .to contain_exactly(relative_both.first_name, relative_only_in_territory2.first_name)

      relative_clone = responsible_clone.relatives.find_by(first_name: relative_only_in_territory2.first_name)
      expect(relative_clone.organisations).to be_empty # il n'était pas dans le territoire 1
      expect(rdv.reload.users).to eq([relative_only_in_territory2])
    end
  end

  context "avec un responsable et un proche dans deux territoires différents" do
    let!(:responsible) { create(:user, organisations: [organisation1]) }
    let!(:relative) { create(:user, :relative, responsible:) }

    before do
      UserProfile.where(user: relative).delete_all
      UserProfile.create!(user: relative, organisation: organisation2)
    end

    it "détecte la famille et la duplique" do
      expect { perform }.to change(User, :count).by(2)

      expect(territories_of(responsible)).to eq([territory1])
      expect(relative.reload.organisations).to be_empty
      expect(relative.responsible).to eq(responsible)

      relative_clone = version_of(relative, territory2)
      expect(relative_clone.responsible).to be_present
      expect(relative_clone.responsible).not_to eq(responsible)
      expect(relative_clone.responsible.organisations).to be_empty
    end
  end

  describe "référents" do
    let!(:user) { create(:user, organisations: [organisation1, organisation2]) }
    let!(:agent1) { create(:agent, basic_role_in_organisations: [organisation1]) }
    let!(:agent2) { create(:agent, basic_role_in_organisations: [organisation2]) }
    let!(:agent_both) { create(:agent, basic_role_in_organisations: [organisation1, organisation2]) }

    before { user.referent_agents = [agent1, agent2, agent_both] }

    it "rattache chaque référent à la fiche du territoire où il travaille" do
      perform
      clone = version_of(user, territory2)

      expect(user.reload.referent_agents).to contain_exactly(agent1, agent_both)
      expect(clone.referent_agents).to contain_exactly(agent2, agent_both)
    end

    context "avec un troisième territoire" do
      let!(:territory3) { create(:territory) }
      let!(:organisation3) { create(:organisation, territory: territory3) }
      let!(:agent23) { create(:agent, basic_role_in_organisations: [organisation2, organisation3]) }

      before do
        user.organisations << organisation3
        user.referent_agents << agent23
      end

      it "copie le référent dans chaque territoire où il travaille" do
        perform
        expect(user.reload.referent_agents).to contain_exactly(agent1, agent_both)
        expect(version_of(user, territory2).referent_agents).to contain_exactly(agent2, agent_both, agent23)
        expect(version_of(user, territory3).referent_agents).to contain_exactly(agent23)
      end
    end
  end

  describe "références externes" do
    let!(:user) { create(:user, organisations: [organisation1, organisation2]) }
    let!(:reference1) { create(:external_reference, item: user, territory: territory1) }
    let!(:reference2) { create(:external_reference, item: user, territory: territory2) }

    it "déplace les références externes du territoire vers la copie" do
      perform
      expect(reference1.reload.item).to eq(user)
      expect(reference2.reload.item).to eq(version_of(user, territory2))
    end
  end
end
