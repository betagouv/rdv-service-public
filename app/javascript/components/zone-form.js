class ZoneForm {
  constructor() {
    this.formElt = document.querySelector('.js-zone-form')
    if (!this.formElt) return

    this.canonicalPath = this.formElt.dataset.canonicalPath
    this.loadingOverlayElt = document.querySelector(".js-loading-overlay")
    this.formElt.
      querySelectorAll('input[name="zone[level]"]').
      forEach(i => i.addEventListener("change", this.onLevelChange))
  }

  onLevelChange = (event) =>
    this.changeGetParamAndRefresh("level", event.currentTarget.value)

  changeGetParamAndRefresh = (name, value) => {
    const urlSearchParams = new URLSearchParams(window.location.search)
    urlSearchParams.set(name, value)
    this.displayLoading()
    window.location = `${this.canonicalPath}?${urlSearchParams}`
  }

  displayLoading = () => this.loadingOverlayElt.classList.remove("fr-hidden")
}

export { ZoneForm };
