// Comble les lacunes d'accessibilité de Tom Select (vérifiées avec axe, cf. spec/features/agents/rdvs/rdv_filters_spec.rb).
// Le champ de saisie (role="combobox") et la liste (role="listbox") sont déjà correctement reliés au <label> par Tom Select ;
// on ajoute ce qui manque pour les lecteurs d'écran et la navigation au clavier.
export function improveAccessibility(tomSelect, { noResultsMessage }) {
  hideOriginalSelect(tomSelect)
  announceSelection(tomSelect)
  announceResults(tomSelect, noResultsMessage)
  removeDecorativeCheckboxes(tomSelect)
  keepAriaSelectedInSync(tomSelect)
  nameRemoveButtons(tomSelect)
  makeClearButtonKeyboardAccessible(tomSelect)
  if (tomSelect.settings.mode === "multi") tomSelect.dropdown_content.setAttribute("aria-multiselectable", "true")
}

// Le <select> d'origine reste dans l'arbre d'accessibilité mais n'a plus de label (Tom Select le redirige vers
// son propre champ) : il est remplacé par le combobox, on le masque aux technologies d'assistance.
function hideOriginalSelect(tomSelect) {
  tomSelect.input.setAttribute("aria-hidden", "true")
}

// Les valeurs sélectionnées sont affichées dans des <div> à côté du champ de saisie : un lecteur d'écran qui
// se place sur le champ ne les lirait pas. On les résume dans un texte masqué relié au champ par aria-describedby.
function announceSelection(tomSelect) {
  const input = tomSelect.control_input
  const summary = createScreenReaderElement(tomSelect, `${input.id}-selection`)
  input.setAttribute("aria-describedby", summary.id)

  const update = () => {
    const labels = tomSelect.items.map((value) => tomSelect.options[value]?.[tomSelect.settings.labelField])
    summary.textContent = labels.length ? `Sélection : ${labels.join(", ")}` : "Aucune sélection"
  }
  tomSelect.on("change", update)
  update()
}

// Tom Select n'annonce pas les résultats : on le fait dans une zone masquée aria-live,
// avec un léger délai pour ne pas annoncer chaque frappe.
function announceResults(tomSelect, noResultsMessage) {
  const status = createScreenReaderElement(tomSelect, `${tomSelect.control_input.id}-status`)
  status.setAttribute("role", "status")
  let timeout

  const message = () => {
    if (tomSelect.loading > 0) return "Chargement…"
    const count = tomSelect.dropdown_content.querySelectorAll(".option").length
    if (count === 0) return noResultsMessage()
    return count === 1 ? "1 résultat disponible" : `${count} résultats disponibles`
  }

  tomSelect.hook("after", "refreshOptions", () => {
    clearTimeout(timeout)
    timeout = setTimeout(() => {
      status.textContent = tomSelect.isOpen ? message() : ""
    }, 300)
  })
  tomSelect.on("dropdown_close", () => {
    clearTimeout(timeout)
    status.textContent = ""
  })
}

// Les cases à cocher du plugin checkbox_options sont purement décoratives (l'état est porté par aria-selected
// sur l'option) : des <input> dans une option créent des contrôles sans label, imbriqués dans un autre contrôle.
// On les retire : la case est dessinée en CSS à partir de la classe .selected de l'option (cf. _tom-select.scss).
function removeDecorativeCheckboxes(tomSelect) {
  tomSelect.hook("after", "refreshOptions", () => {
    tomSelect.dropdown_content.querySelectorAll("input.tomselect-checkbox").forEach((checkbox) => checkbox.remove())
  })
}

// Tom Select met aria-selected="true" sur l'option mise en surbrillance au clavier, et non sur celles qui sont
// réellement sélectionnées : un lecteur d'écran annoncerait « sélectionné » à tort. On aligne aria-selected sur la
// sélection réelle ; l'option en surbrillance reste désignée par aria-activedescendant sur le champ.
function keepAriaSelectedInSync(tomSelect) {
  const sync = () => {
    tomSelect.dropdown_content.querySelectorAll(".option").forEach((option) => {
      option.setAttribute("aria-selected", option.classList.contains("selected") ? "true" : "false")
    })
  }
  tomSelect.hook("after", "refreshOptions", sync)
  tomSelect.hook("after", "setActiveOption", sync)
  tomSelect.on("change", () => setTimeout(sync))
}

// Le bouton « retirer » du plugin remove_button n'a pour nom que « Retirer » : on précise quelle valeur il retire.
function nameRemoveButtons(tomSelect) {
  const name = () => {
    tomSelect.items.forEach((value) => {
      const button = tomSelect.getItem(value)?.querySelector(".remove")
      const label = tomSelect.options[value]?.[tomSelect.settings.labelField]
      button?.setAttribute("aria-label", `Retirer ${label}`)
    })
  }
  tomSelect.on("item_add", name)
  name()
}

// Le bouton d'effacement du plugin est un <div role="button" tabindex="0"> qui ne réagit qu'au clic :
// on le rend utilisable au clavier, comme un vrai bouton (Entrée ou Espace).
function makeClearButtonKeyboardAccessible(tomSelect) {
  const button = tomSelect.wrapper.querySelector(".clear-button")
  button?.addEventListener("keydown", (event) => {
    if (event.key !== "Enter" && event.key !== " ") return
    event.preventDefault()
    event.stopPropagation()
    button.click()
  })
}

// Texte lu par les lecteurs d'écran mais invisible (classe Bootstrap .sr-only)
function createScreenReaderElement(tomSelect, id) {
  const element = document.createElement("div")
  element.id = id
  element.className = "sr-only"
  tomSelect.wrapper.appendChild(element)
  return element
}
