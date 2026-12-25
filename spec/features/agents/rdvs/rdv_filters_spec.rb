# Comportement JS (Tom Select) des filtres de la liste des RDV.
# Ces specs ne testent pas l'apparence, uniquement ce que fait l'interface.
RSpec.describe "Filtres de la liste des RDV", :js do
  let!(:organisation) { create(:organisation) }
  let(:requests) { [] }
  let!(:service) { create(:service) }
  let!(:current_agent) { create(:agent, organisations: [organisation], service: service) }

  before { login_as(current_agent, scope: :agent) }

  def create_rdv(*traits, motif_name: nil, **attributes)
    motif = create(:motif, name: motif_name || "Motif #{SecureRandom.hex(3)}", service: service, organisation: organisation)
    create(:rdv, *traits, organisation: organisation, agents: [current_agent], motif: motif, **attributes)
  end

  # --- Helpers d'interaction ---

  def filter(field)
    find("##{field} + .ts-wrapper")
  end

  def open_filter(field)
    find("##{field}-ts-control").click
  end

  def type_in_filter(field, text)
    find("##{field}-ts-control").fill_in(with: text)
  end

  def choose_option(text)
    find(".ts-dropdown .option", text: text).click
  end

  # Les selects multiples restent ouverts après un choix : on clique ailleurs pour les fermer.
  def close_menus
    find("h1", text: "Liste des RDV").click
  end

  def refresh_list
    close_menus
    click_on "Rafraîchir la liste"
  end

  def selected_items(field)
    all("##{field} + .ts-wrapper .ts-control .item").map { |item| item.text.delete("×").strip }
  end

  def rdv_motifs_displayed
    all(".rdv-item").map(&:text)
  end

  def track_requests
    page.driver.with_playwright_page { |pw| pw.on("request", ->(request) { requests << request.url }) }
  end

  def requests_to(path)
    requests.grep(/#{Regexp.escape(path)}/)
  end

  describe "filtres à chargement complet à l'ouverture (motifs, lieux)" do
    let!(:rdv_rsa) { create_rdv(motif_name: "Accompagnement RSA") }
    let!(:rdv_sante) { create_rdv(motif_name: "Bilan de santé") }

    it "n'embarque pas les options dans la page, et les charge toutes à la première ouverture seulement" do
      track_requests
      visit admin_organisation_rdvs_path(organisation)
      expect(page.html).not_to include("Bilan de santé</option>")
      expect(requests_to("/agents/motifs")).to be_empty

      open_filter("motif_ids")
      expect(page).to have_css(".ts-dropdown .option", text: "Accompagnement RSA")
      expect(page).to have_css(".ts-dropdown .option", text: "Bilan de santé")

      close_menus
      open_filter("motif_ids")
      type_in_filter("motif_ids", "bilan")
      expect(page).to have_no_css(".ts-dropdown .option", text: "Accompagnement RSA")

      expect(requests_to("/agents/motifs").size).to eq 1
    end

    it "filtre la liste en local, sans tenir compte des accents ni de la casse" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("motif_ids")
      type_in_filter("motif_ids", "SANTE")

      expect(page).to have_css(".ts-dropdown .option", text: "Bilan de santé")
      expect(page).to have_no_css(".ts-dropdown .option", text: "Accompagnement RSA")
    end

    it "affiche « Aucun résultat » quand rien ne correspond" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("motif_ids")
      expect(page).to have_css(".ts-dropdown .option", text: "Bilan de santé") # liste chargée
      type_in_filter("motif_ids", "zzzz")

      expect(page).to have_css(".ts-dropdown .no-results", text: "Aucun résultat")
    end

    it "permet de choisir plusieurs motifs, et le filtre est conservé après rafraîchissement" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("motif_ids")
      choose_option("Accompagnement RSA")
      choose_option("Bilan de santé")
      refresh_list

      expect(selected_items("motif_ids")).to contain_exactly("Accompagnement RSA (Sur place)", "Bilan de santé (Sur place)")
      expect(page).to have_css(".rdv-item", count: 2)
    end

    it "filtre les RDV sur le motif choisi, et affiche la sélection au chargement de la page" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("motif_ids")
      choose_option("Bilan de santé")
      refresh_list

      expect(page).to have_css(".rdv-item", text: "Bilan de santé")
      expect(page).to have_no_css(".rdv-item", text: "Accompagnement RSA")
      expect(selected_items("motif_ids")).to eq ["Bilan de santé (Sur place)"]
      expect(page.html).not_to include("Accompagnement RSA</option>")
    end

    it "permet de retirer un motif sélectionné" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [rdv_rsa.motif_id, rdv_sante.motif_id])
      expect(selected_items("motif_ids").size).to eq 2

      find("#motif_ids + .ts-wrapper .item[data-value='#{rdv_rsa.motif_id}'] .remove").click
      refresh_list

      expect(selected_items("motif_ids")).to eq ["Bilan de santé (Sur place)"]
      expect(page).to have_css(".rdv-item", count: 1)
    end

    it "permet de tout effacer avec le bouton d'effacement" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [rdv_rsa.motif_id])
      expect(page).to have_css(".rdv-item", count: 1)

      find("#motif_ids + .ts-wrapper .clear-button").click
      refresh_list

      expect(selected_items("motif_ids")).to be_empty
      expect(page).to have_css(".rdv-item", count: 2)
    end

    it "permet de tout effacer au clavier, avec Entrée ou Espace sur la croix" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [rdv_rsa.motif_id])
      expect(selected_items("motif_ids")).to eq ["Accompagnement RSA (Sur place)"]

      find("#motif_ids + .ts-wrapper .clear-button").send_keys(:enter)
      expect(selected_items("motif_ids")).to be_empty

      open_filter("motif_ids")
      choose_option("Bilan de santé")
      expect(selected_items("motif_ids")).to eq ["Bilan de santé (Sur place)"]
      find("#motif_ids + .ts-wrapper .clear-button").send_keys(:space)
      expect(selected_items("motif_ids")).to be_empty
    end

    it "permet de filtrer sur un lieu" do
      lieu = create(:lieu, name: "Maison des solidarités", organisation: organisation)
      create(:rdv, organisation: organisation, agents: [current_agent], motif: rdv_rsa.motif, lieu: lieu)
      visit admin_organisation_rdvs_path(organisation)
      expect(page).to have_css(".rdv-item", count: 3)

      open_filter("lieu_ids")
      choose_option("Maison des solidarités")
      refresh_list

      expect(selected_items("lieu_ids")).to eq ["Maison des solidarités"]
      expect(page).to have_css(".rdv-item", count: 1)
    end
  end

  describe "filtres à recherche côté serveur (usager, agent)" do
    let!(:martin) { create(:user, first_name: "Paul", last_name: "Martin", organisations: [organisation]) }
    let!(:durand) { create(:user, first_name: "Anne", last_name: "Durand", organisations: [organisation]) }
    let!(:rdv_martin) { create_rdv(users: [martin]) }
    let!(:rdv_durand) { create_rdv(users: [durand]) }

    it "ne cherche rien tant que rien n'est tapé, puis cherche à la saisie" do
      track_requests
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      expect(page).to have_css(".ts-dropdown .no-results", text: "Commencez à taper pour rechercher")
      expect(requests_to("/users/search")).to be_empty

      type_in_filter("user_id", "durand")
      expect(page).to have_css(".ts-dropdown .option", text: "DURAND Anne")
      expect(requests_to("/users/search")).not_to be_empty
    end

    it "oublie les résultats quand la saisie est effacée" do
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "durand")
      expect(page).to have_css(".ts-dropdown .option", text: "DURAND Anne")
      expect(page).to have_no_css(".ts-dropdown .no-results", text: "Commencez à taper", visible: :visible)

      type_in_filter("user_id", "")
      expect(page).to have_css(".ts-dropdown .no-results", text: "Commencez à taper pour rechercher")
      expect(page).to have_no_css(".ts-dropdown .option")
    end

    it "filtre les RDV sur l'usager choisi, et conserve la sélection" do
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "durand")
      choose_option("DURAND Anne")
      refresh_list

      expect(selected_items("user_id").first).to include("DURAND Anne")
      expect(page).to have_css(".rdv-item", count: 1)
      expect(page).to have_css(".rdv-item", text: "Anne DURAND")
    end

    it "n'affiche que les résultats de la dernière recherche" do
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "martin")
      expect(page).to have_css(".ts-dropdown .option", text: "MARTIN Paul")

      type_in_filter("user_id", "durand")
      expect(page).to have_css(".ts-dropdown .option", text: "DURAND Anne")
      expect(page).to have_no_css(".ts-dropdown .option", text: "MARTIN Paul")
    end

    it "affiche « Aucun résultat » quand la recherche ne trouve rien" do
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "zzzzzz")

      expect(page).to have_css(".ts-dropdown .no-results", text: "Aucun résultat")
    end

    it "affiche les résultats du serveur même quand la saisie n'est pas dans le libellé (ID de l'usager)" do
      # la recherche par ID exige au moins 3 chiffres (cf. TextSearch.looks_like_an_id?) : on fixe l'ID
      create(:user, id: 123_456, last_name: "Bernard", organisations: [organisation])
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "123456")

      expect(page).to have_css(".ts-dropdown .option", text: "BERNARD")
      expect(page).to have_css(".ts-dropdown .option", text: "(ID=123456)")
    end

    it "permet de vider la sélection avec le bouton d'effacement" do
      visit admin_organisation_rdvs_path(organisation, user_id: martin.id)
      expect(page).to have_css(".rdv-item", count: 1)

      find("#user_id + .ts-wrapper .clear-button").click
      click_on "Rafraîchir la liste"

      expect(selected_items("user_id")).to be_empty
      expect(page).to have_css(".rdv-item", count: 2)
    end

    it "permet de filtrer sur un agent" do
      autre_agent = create(:agent, first_name: "Sophie", last_name: "Lemaire", organisations: [organisation], service: service)
      rdv_de_sophie = create_rdv(agents: [autre_agent], motif_name: "Motif de Sophie")
      visit admin_organisation_rdvs_path(organisation)

      filter("agent_id").click
      type_in_filter("agent_id", "lemaire")
      choose_option("LEMAIRE Sophie")
      refresh_list

      expect(page).to have_css(".rdv-item", count: 1)
      expect(page).to have_css(".rdv-item", text: rdv_de_sophie.motif.name)
    end
  end

  describe "filtre de statut" do
    let!(:rdv_honore) { create_rdv(:past, status: "seen", motif_name: "Motif honoré") }
    let!(:rdv_absent) { create_rdv(:past, status: "noshow", motif_name: "Motif absent") }
    let!(:rdv_a_venir) { create_rdv(:future, motif_name: "Motif à venir") }

    it "permet de choisir plusieurs statuts" do
      visit admin_organisation_rdvs_path(organisation)
      expect(page).to have_css(".rdv-item", count: 3)

      open_filter("status")
      choose_option("Rendez-vous honoré")
      choose_option("Absence non excusée")
      refresh_list

      expect(selected_items("status")).to contain_exactly("Rendez-vous honoré", "Absence non excusée")
      expect(page).to have_css(".rdv-item", count: 2)
      expect(page).to have_no_css(".rdv-item", text: "Motif à venir")
    end

    it "gère les statuts qui dépendent de la date (à venir, à renseigner)" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("status")
      choose_option("Rendez-vous à venir")
      refresh_list

      expect(page).to have_css(".rdv-item", count: 1)
      expect(page).to have_css(".rdv-item", text: "Motif à venir")
    end

    it "pré-sélectionne le statut d'un lien ancien format (?status=unknown_future)" do
      visit admin_organisation_rdvs_path(organisation, status: "unknown_future")

      expect(selected_items("status")).to eq ["Rendez-vous à venir"]
      expect(page).to have_css(".rdv-item", count: 1)
    end

    it "permet de retirer un statut puis de tout effacer" do
      visit admin_organisation_rdvs_path(organisation, status: %w[seen noshow])
      expect(page).to have_css(".rdv-item", count: 2)

      find("#status + .ts-wrapper .item[data-value='seen'] .remove").click
      refresh_list
      expect(selected_items("status")).to eq ["Absence non excusée"]
      expect(page).to have_css(".rdv-item", count: 1)

      find("#status + .ts-wrapper .clear-button").click
      refresh_list
      expect(selected_items("status")).to be_empty
      expect(page).to have_css(".rdv-item", count: 3)
    end
  end

  describe "filtre d'organisations (agent dans plusieurs organisations)" do
    let!(:autre_orga) { create(:organisation, name: "Autre orga") }
    let!(:current_agent) { create(:agent, basic_role_in_organisations: [organisation, autre_orga], service: service) }

    # le champ est quasi plein de tags : on clique dans sa zone vide, à droite des organisations sélectionnées
    def open_organisations
      page.driver.with_playwright_page { |pw| pw.click("#scoped_organisation_ids + .ts-wrapper .ts-control", position: { x: 300, y: 10 }) }
    end

    it "charge la liste des organisations à l'ouverture seulement" do
      track_requests
      visit admin_organisation_rdvs_path(organisation)
      expect(page.html).not_to include("Autre orga</option>")
      expect(requests_to("/agents/organisations")).to be_empty

      open_organisations

      expect(page).to have_css(".ts-dropdown .option", text: "Autre orga")
      expect(page).to have_css(".ts-dropdown .option", text: "Toutes")
      expect(requests_to("/agents/organisations").size).to eq 1
    end

    it "recharge la liste des RDV dès qu'on change d'organisation, et élargit les motifs proposés" do
      create(:motif, name: "Motif orga courante", organisation: organisation, service: service)
      create(:motif, name: "Motif autre orga", organisation: autre_orga, service: service)
      visit admin_organisation_rdvs_path(organisation)

      open_filter("motif_ids")
      expect(page).to have_css(".ts-dropdown .option", text: "Motif orga courante")
      expect(page).to have_no_css(".ts-dropdown .option", text: "Motif autre orga")
      close_menus

      open_organisations
      choose_option("Autre orga") # soumet le formulaire sans clic sur « Rafraîchir la liste »

      expect(page).to have_css("#scoped_organisation_ids + .ts-wrapper .item", text: "Autre orga")
      open_filter("motif_ids")
      expect(page).to have_css(".ts-dropdown .option", text: "Motif autre orga")
      expect(page).to have_css(".ts-dropdown .option", text: "Motif orga courante")
    end
  end

  # Pas de RDV affichés dans ces specs : axe analyse toute la page, et on ne veut vérifier que les filtres.
  describe "accessibilité" do
    let!(:motif_rsa) { create(:motif, name: "Accompagnement RSA", service: service, organisation: organisation) }
    let!(:motif_sante) { create(:motif, name: "Bilan de santé", service: service, organisation: organisation) }
    let!(:martin) { create(:user, first_name: "Paul", last_name: "Martin", organisations: [organisation]) }

    def open_filter_with_keyboard(field)
      find("##{field}-ts-control", visible: :all).send_keys(:down)
    end

    it "ne présente aucune violation axe, filtres fermés puis menu ouvert au clavier" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [motif_rsa.id], user_id: martin.id)
      expect(page).to be_axe_clean

      open_filter_with_keyboard("motif_ids")
      expect(page).to have_css(".ts-dropdown .option", text: "Bilan de santé")
      expect(page).to be_axe_clean
    end

    it "ne présente aucune violation axe sur les résultats d'une recherche, ni sur « Aucun résultat »" do
      visit admin_organisation_rdvs_path(organisation)
      filter("user_id").click
      type_in_filter("user_id", "martin")
      expect(page).to have_css(".ts-dropdown .option", text: "MARTIN Paul")
      expect(page).to be_axe_clean

      type_in_filter("user_id", "zzzzzz")
      expect(page).to have_css(".ts-dropdown .no-results")
      expect(page).to be_axe_clean
    end

    it "relie chaque champ à son libellé, et résume la sélection pour les lecteurs d'écran" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [motif_rsa.id, motif_sante.id])

      expect(page).to have_field("Motifs", type: "text", visible: :all) # le champ de saisie est associé au <label>
      description_id = find("#motif_ids-ts-control", visible: :all)["aria-describedby"]
      expect(find("##{description_id}", visible: :all).text(:all)).to eq "Sélection : Accompagnement RSA (Sur place), Bilan de santé (Sur place)"
      expect(page).to have_css("#motif_ids-ts-dropdown[aria-multiselectable='true']", visible: :all)
    end

    it "indique par aria-selected les options réellement sélectionnées, pas celle qui est en surbrillance" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [motif_rsa.id])
      open_filter_with_keyboard("motif_ids")

      expect(page).to have_css(".ts-dropdown .option[aria-selected='true']", text: "Accompagnement RSA", wait: 2)
      expect(page).to have_css(".ts-dropdown .option[aria-selected='false']", text: "Bilan de santé")
    end

    it "donne un nom explicite aux boutons de retrait et d'effacement" do
      visit admin_organisation_rdvs_path(organisation, motif_ids: [motif_rsa.id])

      expect(page).to have_css("#motif_ids + .ts-wrapper .item .remove[aria-label='Retirer Accompagnement RSA (Sur place)']")
      expect(page).to have_css("#motif_ids + .ts-wrapper .clear-button[title='Tout effacer']")
    end

    it "n'expose pas au clavier la croix d'effacement quand il n'y a rien à effacer" do
      visit admin_organisation_rdvs_path(organisation)

      expect(page).to have_css("#motif_ids + .ts-wrapper")
      expect(page).to have_no_css("#motif_ids + .ts-wrapper .clear-button")
    end

    it "annonce le nombre de résultats disponibles" do
      visit admin_organisation_rdvs_path(organisation)
      open_filter("motif_ids")
      expect(page).to have_css("#motif_ids-ts-control-status", text: "2 résultats disponibles", visible: :all)

      type_in_filter("motif_ids", "bilan")
      expect(page).to have_css("#motif_ids-ts-control-status", text: "1 résultat disponible", visible: :all)

      type_in_filter("motif_ids", "zzzz")
      expect(page).to have_css("#motif_ids-ts-control-status", text: "Aucun résultat", visible: :all)
    end
  end
end
