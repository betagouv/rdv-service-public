import { Controller } from "@hotwired/stimulus"
import TomSelect from "tom-select"
import { improveAccessibility } from "./tom_select_accessibility"

// Transforme un <select> en Tom Select. Trois modes, selon data-tom-select-mode-value :
//
// - "local" (défaut) : toutes les options sont dans le HTML, le filtrage se fait en JS.
//   Pour les listes courtes ou énumérées (ex. statut).
//
// - "lazy" : seules les options sélectionnées sont dans le HTML. La liste COMPLÈTE est chargée
//   une seule fois, à la première ouverture du select, puis le filtrage se fait en JS.
//   Pour les listes potentiellement longues mais bornées (ex. motifs, lieux, organisations).
//
// - "search" : seules les options sélectionnées sont dans le HTML. Les options sont cherchées
//   côté serveur à chaque saisie. Pour les listes non bornées (ex. agents, usagers).
//
// Les modes "lazy" et "search" nécessitent data-tom-select-url-value : un endpoint JSON qui répond
// { results: [{ id, text, group? }, ...] } (et accepte un paramètre `term` en mode "search").
//
// Option : data-tom-select-checkboxes-value="true" affiche une case à cocher devant chaque option.
//
// Tom Select émet un vrai événement `change` natif sur le <select> :
// les `data-action="change->..."` de Stimulus fonctionnent donc directement.
export default class extends Controller {
  static values = {
    url: String,
    mode: { type: String, default: "local" },
    checkboxes: Boolean,
  }

  connect() {
    this.listLoaded = false // mode "lazy" : la liste complète a déjà été chargée
    this.foundIds = new Set() // mode "search" : ids renvoyés par la dernière recherche
    this.tomSelect = new TomSelect(this.element, this.config())
    this.ignoreInputInPasswordManagers()
    improveAccessibility(this.tomSelect, { noResultsMessage: () => this.noResultsMessage() })
  }

  disconnect() {
    this.tomSelect?.destroy()
  }

  // --- Configuration ---

  config() {
    const config = this.commonConfig()
    if (this.modeValue === "lazy") return { ...config, ...this.remoteConfig(), ...this.lazyConfig() }
    if (this.modeValue === "search") return { ...config, ...this.remoteConfig(), ...this.searchConfig() }
    return config
  }

  commonConfig() {
    const multiple = this.element.multiple
    const plugins = [{ name: "clear_button", options: { title: "Tout effacer" } }]
    if (multiple) plugins.push({ name: "remove_button", options: { title: "Retirer" } })
    if (this.checkboxesValue) plugins.push("checkbox_options")

    return {
      plugins,
      // L'option vide (ex. « Tous ») n'est pas un choix : Tom Select l'utilise comme placeholder,
      // et le bouton d'effacement permet de revenir à « aucune valeur ».
      allowEmptyOption: false,
      hidePlaceholder: true, // « Tous » ne s'affiche que quand rien n'est sélectionné
      closeAfterSelect: !multiple,
      maxOptions: null, // pas de limite d'affichage
      refreshThrottle: 50,
      render: {
        // Ces messages sont visuels uniquement : ils ne sont pas des options du listbox, et sont annoncés
        // aux lecteurs d'écran par la zone aria-live (cf. tom_select_accessibility.js).
        no_results: () => `<div class="no-results" aria-hidden="true">${this.noResultsMessage()}</div>`,
        // Affiché quand shouldLoad est faux (mode "search" : rien n'a encore été saisi)
        not_loading: () => `<div class="no-results" aria-hidden="true">${this.noResultsMessage()}</div>`,
        loading: () => '<div class="spinner-border spinner-border-sm m-2" aria-hidden="true"></div>',
      },
    }
  }

  // Options chargées depuis l'endpoint JSON (modes "lazy" et "search")
  remoteConfig() {
    return {
      valueField: "id",
      labelField: "text",
      searchField: ["text"],
      optgroupField: "group",
      lockOptgroupOrder: true,
      load: (term, callback) => this.load(term, callback),
    }
  }

  lazyConfig() {
    return {
      preload: "focus", // chargement à la première ouverture
      loadThrottle: null, // pas de délai : la liste se charge dès le clic
      // Tom Select n'affiche « Aucun résultat » que si shouldLoad est vrai pour la saisie en cours :
      // on l'autorise donc dès qu'on tape, et load() ne refait pas la requête.
      shouldLoad: (term) => !this.listLoaded || term.length > 0,
    }
  }

  searchConfig() {
    return {
      // Quand on efface la saisie, on oublie les résultats de la recherche précédente
      onType: (term) => {
        if (term !== "") return
        this.replaceFoundOptions([])
        this.tomSelect.refreshOptions(false)
      },
      shouldLoad: (term) => term.length > 0,
      loadThrottle: 500, // évite une requête à chaque frappe
      // C'est le serveur qui filtre (il peut chercher sur des champs absents du libellé : ID, email,
      // téléphone…) : on affiche exactement les résultats de sa dernière réponse, sans refiltrer
      // localement sur le libellé.
      score: () => (option) => (this.foundIds.has(String(option.id)) ? 1 : 0),
    }
  }

  noResultsMessage() {
    const nothingTypedYet = this.modeValue === "search" && !this.tomSelect?.lastValue
    return nothingTypedYet ? "Commencez à taper pour rechercher" : "Aucun résultat"
  }

  // --- Chargement des options ---

  async load(term, callback) {
    if (this.modeValue === "lazy" && this.listLoaded) return callback() // filtrage local

    try {
      const results = await this.fetchResults(term)
      // La saisie a changé (ex. champ vidé) pendant la requête : cette réponse est périmée
      if (this.modeValue === "search" && term !== this.tomSelect.lastValue) return callback()
      this.addOptionGroups(results)
      if (this.modeValue === "lazy") this.listLoaded = true
      if (this.modeValue === "search") this.replaceFoundOptions(results)
      callback(results)
    } catch (error) {
      console.error(error)
      callback()
    }
  }

  async fetchResults(term) {
    const url = new URL(this.urlValue, window.location.origin)
    if (this.modeValue === "search") url.searchParams.set("term", term)

    const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    return (await response.json()).results
  }

  addOptionGroups(results) {
    results.forEach(({ group }) => {
      if (group && !(group in this.tomSelect.optgroups)) {
        this.tomSelect.addOptionGroup(group, { label: group })
      }
    })
  }

  // En mode recherche, les résultats remplacent ceux de la recherche précédente
  // (Tom Select conserve les options sélectionnées).
  replaceFoundOptions(results) {
    this.foundIds = new Set(results.map(({ id }) => String(id)))
    this.tomSelect.clearOptions()
  }

  // --- Ajustements du champ ---

  // Le champ de saisie créé par Tom Select est un <input type="text"> : les gestionnaires de mots de passe
  // (1Password, LastPass, Bitwarden…) le prennent pour un champ d'identifiant et y affichent leur icône.
  ignoreInputInPasswordManagers() {
    const attributes = {
      autocomplete: "off",
      "data-1p-ignore": "true",
      "data-lpignore": "true",
      "data-bwignore": "true",
      "data-form-type": "other",
    }
    Object.entries(attributes).forEach(([name, value]) => this.tomSelect.control_input.setAttribute(name, value))
  }
}
