import { Controller } from "@hotwired/stimulus"

// Recharge la page vers l'URL donnée (checked / unchecked) quand la case change
export default class extends Controller {
  toggle(event) {
    const url = new URL(window.location.href)

    if (event.target.checked) {
      url.searchParams.set("show_details", "true")
    } else {
      url.searchParams.delete("show_details")
    }

    window.location.assign(url)
  }
}
