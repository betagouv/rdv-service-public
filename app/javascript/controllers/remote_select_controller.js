import { Controller } from "@hotwired/stimulus"
import TomSelect from "tom-select"

// Select (multiple ou non) dont les options sont chargées à la demande depuis un endpoint JSON,
// pour éviter d'embarquer des centaines d'<option> dans le HTML.
//
// Seules les options déjà sélectionnées sont rendues côté serveur.
// L'endpoint doit répondre { results: [{ id, text, group? }, ...] } et accepter un paramètre `term`.
//
// Usage :
//   select data-controller="remote-select" data-remote-select-url-value="/agents/motifs/search"
//
// Tom Select émet un vrai événement `change` natif sur le <select> :
// les `data-action="change->..."` Stimulus fonctionnent donc directement.
export default class extends Controller {
  static values = { url: String }

  connect() {
    this.tomSelect = new TomSelect(this.element, {
      plugins: this.element.multiple ? ["remove_button", "clear_button"] : ["clear_button"],
      valueField: "id",
      labelField: "text",
      searchField: ["text"],
      optgroupField: "group",
      lockOptgroupOrder: true,
      closeAfterSelect: !this.element.multiple,
      maxOptions: null, // le serveur limite déjà le nombre de résultats
      preload: "focus", // la liste (non filtrée) se charge à la première ouverture
      shouldLoad: () => true, // y compris pour une saisie vide
      load: (term, callback) => this.load(term, callback),
      render: {
        loading: () => '<div class="spinner-border spinner-border-sm m-2" role="status"><span class="sr-only">Chargement…</span></div>',
        no_results: () => '<div class="no-results">Aucun résultat</div>',
      },
    })
  }

  disconnect() {
    this.tomSelect?.destroy()
  }

  async load(term, callback) {
    try {
      const url = new URL(this.urlValue, window.location.origin)
      url.searchParams.set("term", term)
      const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)

      const { results } = await response.json()
      results.forEach(({ group }) => {
        if (group && !(group in this.tomSelect.optgroups)) {
          this.tomSelect.addOptionGroup(group, { label: group })
        }
      })
      callback(results)
    } catch (error) {
      console.error(error)
      callback()
    }
  }
}
