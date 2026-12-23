import { Controller } from "@hotwired/stimulus"
import TomSelect from "tom-select"

// Transforme un <select> en Tom Select. Trois modes selon la présence de data-tom-select-mode-value :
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
// L'option data-tom-select-checkboxes-value="true" affiche une case à cocher devant chaque option
// (plugin checkbox_options), utile pour les listes à sélection multiple.
// Le bouton d'effacement (plugin clear_button) est présent sur tous les selects.
//
// Les modes "lazy" et "search" nécessitent data-tom-select-url-value, un endpoint JSON répondant
// { results: [{ id, text, group? }, ...] } (et acceptant un paramètre `term` en mode "search").
//
// Tom Select émet un vrai événement `change` natif sur le <select> :
// les `data-action="change->..."` Stimulus fonctionnent donc directement.
export default class extends Controller {
  static values = {
    url: String,
    mode: { type: String, default: "local" },
    checkboxes: Boolean,
  }

  connect() {
    this.loaded = false
    this.resultIds = new Set() // mode "search" : ids renvoyés par la dernière recherche
    this.tomSelect = new TomSelect(this.element, this.config())
    this.disablePasswordManagers(this.tomSelect.control_input)
  }

  // Le champ de saisie créé par Tom Select est un <input type="text"> : les gestionnaires de mots de passe
  // (1Password, LastPass, Bitwarden…) le prennent pour un champ d'identifiant et y affichent leur icône.
  disablePasswordManagers(input) {
    input.setAttribute("autocomplete", "off")
    input.setAttribute("data-1p-ignore", "true")
    input.setAttribute("data-lpignore", "true")
    input.setAttribute("data-bwignore", "true")
    input.setAttribute("data-form-type", "other")
  }

  disconnect() {
    this.tomSelect?.destroy()
  }

  config() {
    const multiple = this.element.multiple
    const plugins = ["clear_button"]
    if (multiple) plugins.push("remove_button")
    if (this.checkboxesValue) plugins.push("checkbox_options")
    const config = {
      plugins,
      // L'option vide (ex. « Tous ») n'est pas un choix : Tom Select l'utilise comme placeholder
      // et le bouton d'effacement permet de revenir à « aucune valeur ».
      allowEmptyOption: false,
      closeAfterSelect: !multiple,
      maxOptions: null,
      hidePlaceholder: true, // « Tous » ne s'affiche que quand rien n'est sélectionné
      refreshThrottle: 50,
      render: {
        no_results: () => `<div class="no-results">${this.noResultsMessage()}</div>`,
        loading: () => '<div class="spinner-border spinner-border-sm m-2" role="status"><span class="sr-only">Chargement…</span></div>',
      },
    }
    if (this.modeValue === "local") return config

    return {
      ...config,
      valueField: "id",
      labelField: "text",
      searchField: ["text"],
      optgroupField: "group",
      lockOptgroupOrder: true,
      load: (term, callback) => this.load(term, callback),
      ...(this.modeValue === "lazy"
        ? {
            preload: "focus", // chargement à la première ouverture
            shouldLoad: () => !this.loaded, // une seule fois : le filtrage est ensuite local
            loadThrottle: null, // pas de délai : la liste se charge dès le clic
          }
        : {
            shouldLoad: (term) => term.length > 0,
            loadThrottle: 500, // évite une requête à chaque frappe
            // C'est le serveur qui filtre (il peut chercher sur des champs absents du libellé : ID, email,
            // téléphone…) : on affiche exactement les résultats de sa dernière réponse, sans refiltrer
            // localement sur le libellé.
            score: () => (option) => (this.resultIds.has(String(option.id)) ? 1 : 0),
          }),
    }
  }

  noResultsMessage() {
    return this.modeValue === "search" && !this.tomSelect?.lastValue
      ? "Commencez à taper pour rechercher"
      : "Aucun résultat"
  }

  async load(term, callback) {
    try {
      const url = new URL(this.urlValue, window.location.origin)
      if (this.modeValue === "search") url.searchParams.set("term", term)
      const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)

      const { results } = await response.json()
      results.forEach(({ group }) => {
        if (group && !(group in this.tomSelect.optgroups)) {
          this.tomSelect.addOptionGroup(group, { label: group })
        }
      })
      if (this.modeValue === "lazy") this.loaded = true
      // En mode recherche, les résultats remplacent ceux de la recherche précédente (les options
      // sélectionnées sont conservées par Tom Select).
      if (this.modeValue === "search") {
        this.resultIds = new Set(results.map(({ id }) => String(id)))
        this.tomSelect.clearOptions()
      }
      callback(results)
    } catch (error) {
      console.error(error)
      callback()
    }
  }
}
