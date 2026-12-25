module TomSelectHelper
  # Attributs `data` qui branchent le contrôleur Stimulus `tom-select` sur un <select>
  # (voir app/javascript/controllers/tom_select_controller.js pour le détail des modes).
  def tom_select_data(mode: "local", url: nil, checkboxes: false, **other_data)
    {
      controller: "tom-select",
      "tom-select-mode-value": mode,
      "tom-select-url-value": url,
      "tom-select-checkboxes-value": (true if checkboxes),
    }.merge(other_data).compact
  end
end
