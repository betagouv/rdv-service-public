RSpec.describe "Tout le monde peut nous contacter" do
  stub_env_with ZAMMAD_API_TOKEN: "abcd1234efgh"

  let(:headers) { { "Content-Type": "application/json" } }
  let!(:ticket_creation) do
    stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
      .to_return(status: 201, headers:, body: %({ "id": 1123 }))
  end

  before do
    stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
      .with(query: hash_including({}))
      .to_return(status: 200, headers:, body: "[]")
    stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users")
      .to_return(status: 201, headers:, body: %({ "id": 445 }))
    stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tags/add").to_return(status: 201)
  end

  context "un usager nous contacte car il n’arrive pas à annuler son RDV" do
    it "créé un ticket Zammad" do
      visit "/"
      click_on "Contact"

      # étape d’aiguillage basée sur le rôle
      expect(page).to have_content("Vous êtes…")
      find(:label, text: /Vous êtes un·e particulier·ère/).click # on ne peut pas utiliser choose car le radio input est caché par le CSS du DSFR
      click_on "Valider"

      expect(page).to have_content("Veuillez sélectionner la raison qui correspond le mieux à votre situation")
      find(:label, text: /Vous souhaitez prendre un RDV/).click
      click_on "Valider"

      expect(page).to have_content("Sélectionnez un service puis un motif")
      click_on "modifier"

      find(:label, text: /Vous souhaitez annuler votre RDV/).click
      click_on "Valider"

      expect(page).to have_content("Comment annuler votre RDV ?")
      click_on "Contacter l’équipe de RDV Solidarités"

      fill_in "Votre prénom", with: "Tamara"
      fill_in "Votre email", with: "tamara.dupont@provider.fr"
      fill_in "Votre message", with: "Je suis tout à fait perdue !"
      click_on "Envoyer votre demande" # on clique avant d’avoir rempli le nom de famille
      sleep(0.5)
      expect(page).to have_content("Formulaire de contact") # on devrait toujours être sur la même page
      fill_in "Votre nom de famille", with: "Dupont"
      click_on "Envoyer votre demande"
      expect(page).to have_content("Votre demande de support a bien été envoyée")
      expect(ticket_creation).to have_been_requested
    end
  end

  context "un agent non connecté nous contacte depuis le formulaire de contact" do
    it "créé un ticket Zammad" do
      visit "/"
      click_on "Contact"

      # étape d’aiguillage basée sur le rôle
      expect(page).to have_content("Vous êtes…")
      find(:label, text: /Vous êtes un·e agent du service public/).click
      click_on "Valider"

      expect(page).to have_content("Veuillez sélectionner la raison qui correspond le mieux à votre besoin d’aide")
      find(:label, text: /Autre raison/).click
      click_on "Valider"

      expect(page).to have_content("Formulaire de contact")
      fill_in "Votre prénom", with: "Inès"
      fill_in "Votre nom de famille", with: "Erdo"
      fill_in "Votre email", with: "ines.erdo@aude.fr"
      fill_in "Votre message", with: "Je n’arrive plus à me connecter"
      click_on "Envoyer votre demande"
      expect(page).to have_content("Votre demande de support a bien été envoyée")
      expect(ticket_creation).to have_been_requested
    end
  end

  context "quand Zammad est indisponible" do
    it "affiche une erreur, conserve la saisie et permet de revalider" do
      stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
        .to_timeout.then
        .to_return(status: 201, headers:, body: %({ "id": 1123 }))

      visit "/aide/demande_support/new?role=agent&sujet=Connexion"
      fill_in "Votre prénom", with: "Inès"
      fill_in "Votre nom de famille", with: "Erdo"
      fill_in "Votre email", with: "ines.erdo@aude.fr"
      fill_in "Votre message", with: "Je n’arrive plus à me connecter"
      click_on "Envoyer votre demande"

      expect(page).to have_content("Votre demande n’a pas pu être envoyée")
      expect(page).to have_field("La raison de votre message", with: "Connexion")
      expect(page).to have_field("Votre prénom", with: "Inès")
      expect(page).to have_field("Votre nom de famille", with: "Erdo")
      expect(page).to have_field("Votre email", with: "ines.erdo@aude.fr")
      expect(page).to have_field("Votre message", with: "Je n’arrive plus à me connecter")
      expect(sentry_events.size).to eq(1)

      click_on "Envoyer votre demande"
      expect(page).to have_content("Votre demande de support a bien été envoyée")
    end
  end

  context "un agent non connecté sélectionne une raison gérée par l’administrateur de son organisation" do
    it "l’invite à se connecter plutôt que de lui montrer les administrateurs" do
      visit "/aide/aiguillage_agent"

      expect(page).to have_content("Veuillez sélectionner la raison qui correspond le mieux à votre besoin d’aide")
      find(:label, text: /Gérer les agents de mon organisation/).click
      click_on "Valider"

      expect(page).to have_content("Connectez-vous pour accéder à vos organisations et contacter un administrateur")
      expect(page).to have_link("Se connecter")
    end
  end

  context "un agent connecté sélectionne une raison gérée par l’administrateur de son organisation" do
    let!(:organisation) { create(:organisation, name: "MDS Montreuil") }
    let!(:agent) { create(:agent, basic_role_in_organisations: [organisation]) }

    it "lui montre les administrateurs de son organisation" do
      login_as(agent, scope: :agent)
      visit "/aide/aiguillage_agent"

      expect(page).to have_content("Veuillez sélectionner la raison qui correspond le mieux à votre besoin d’aide")
      find(:label, text: /Gérer les agents de mon organisation/).click
      click_on "Valider"

      expect(page).to have_link("Contacter un administrateur de l’organisation MDS Montreuil")
    end
  end

  context "quand un robot essaye d'injecter un `role` invalide" do
    it "à l'affichage : ignore la valeur injectée" do
      visit "/aide/demande_support/new?role=#{ERB::Util.url_encode('usager; DELETE * FROM users;')}"
      expect(page).to have_content("Formulaire de contact")
      expect(page).to have_select("Vous êtes…", selected: nil) # aucune valeur sélectionnée
    end

    it "à la validation : affiche un message d'erreur qui bloque la validation du formulaire", type: :request do
      role = "1234; DELETE * FROM users;"
      full_form = { role:, sujet: "Help", email: "valide@ok.fr", first_name: "Guy", last_name: "Vineup", message: "Ça marche pas" }

      post "/aide/demande_support", params: { demande_support_form: full_form }

      expect(a_request(:any, /zammad/)).not_to have_been_made

      expect(response.body).to include("Role doit être rempli·e")
    end
  end

  context "quand un robot essaye d'injecter un `aiguillage_usager_form[raison]` invalide" do
    it "la valeur est considérée comme nulle et donc on affiche le formulaire de choix de raison" do
      visit "/aide/aiguillage_usager?aiguillage_usager_form[raison]=#{ERB::Util.url_encode('1234; DELETE * FROM users;')}"
      expect(page).to have_content("Veuillez sélectionner la raison qui correspond le mieux à votre situation")
    end
  end
end
