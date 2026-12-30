module MotifsHelper
  def sort_motifs_by_service(motifs_by_service)
    motifs_by_service.sort_by do |service_and_motifs|
      service, _motifs = service_and_motifs
      service ? I18n.transliterate(service.name.downcase) : ""
    end.sort_by do |service, _motifs|
      service.present? ? 1 : 0 # Permet de mettre les motifs sans service au début de la liste
    end
  end

  def motif_name_and_location_type(motif)
    "#{motif.name} (#{motif.human_attribute_value(:location_type)})"
  end

  def motif_name_with_status(motif)
    label = motif.name
    label += " (archivé)" if motif.archived?
    label
  end

  def motif_name_with_location_type_and_status(motif)
    label = motif.name
    label += " (#{motif.human_attribute_value(:location_type)})"
    label += " (archivé)" if motif.archived?
    label
  end

  def motif_name_with_location_and_group_type(motif)
    "#{motif.name} - #{'RDV collectif ' if motif.collectif?}#{motif.human_attribute_value(:location_type)} "
  end

  def motif_name_and_service(motif)
    [motif.name, motif.service_name].compact.join(" - ")
  end

  def motif_name_with_special_location_type(motif)
    motif.public_office? ? motif.name : motif_name_and_location_type(motif)
  end

  def motif_name_with_location_type_and_badges(motif)
    tag.span(motif_name_and_location_type(motif)) + motif_badges(motif)
  end

  def motif_badges(motif, only: %i[bookable_by_invited_users bookable_by_everyone bookable_by_agents_and_prescripteurs for_secretariat follow_up collectif archived])
    safe_join(only.select { motif.send("#{_1}?") }.map { build_badge_tag_for(_1) })
  end

  def build_badge_tag_for(badge_name)
    classes = {
      bookable_by_invited_users: "fr-badge--success fr-badge--no-icon",
      bookable_by_everyone: "fr-badge--success fr-badge--no-icon",
      bookable_by_agents_and_prescripteurs: "fr-badge--success fr-badge--no-icon",
      for_secretariat: "fr-badge--info  fr-badge--no-icon",
      follow_up: "fr-badge--info  fr-badge--no-icon",
      collectif: "fr-badge--purple-glycine fr-icon-team-fill fr-badge--icon-left",
      archived: "",
    }
    tag.span(I18n.t("motifs.badges.#{badge_name}"), class: "fr-ml-1v fr-badge fr-badge--sm #{classes[badge_name]}")
  end

  # L'option "agents_and_prescripteurs_and_invited_users"
  # n'est offerte que dans des organisations RDV-I.
  def bookable_by_types(rdvi_mode:)
    if rdvi_mode
      Motif.bookable_bies.keys
    else
      Motif.bookable_bies.keys - ["agents_and_prescripteurs_and_invited_users"]
    end
  end

  def bookable_by_filter_options(rdvi_mode:)
    [["-", ""]] + bookable_by_types(rdvi_mode: rdvi_mode).map { [t("admin.motifs.bookable_by_types.#{_1}"), _1] }
  end

  def min_max_delay_options
    [["1/2 heure", 30.minutes], ["1 heure", 1.hour], ["2 heures", 2.hours],
     ["3 heures", 3.hours], ["6 heures", 6.hours], ["12 heures", 12.hours],
     ["1 jour", 1.day], ["2 jours", 2.days], ["3 jours", 3.days], ["1 semaine", 1.week], ["2 semaines", 2.weeks], ["3 semaines", 3.weeks],
     ["1 mois", 1.month], ["6 semaines", 6.weeks], ["2 mois", 2.months], ["3 mois", 3.months], ["6 mois", 6.months], ["1 an", 1.year],]
  end

  def min_max_delay_int_to_human(int_value)
    min_max_delay_options.to_h { |arr| [arr[0], arr[1].to_i] }.invert[int_value]
  end

  def text_color(color)
    return "white" if color.blank?

    dark_or_light?(color) ? "#000000" : "#FFFFFF"
  end

  def dark_or_light?(color)
    convert_hexa_color_to_yiq(color) >= 128 # 128 is the frontier between dark and light
  end

  def convert_hexa_color_to_yiq(color)
    red, green, blue = *convert_hexa_color_to_rgb(color)
    ((red * 299) + (green * 587) + (blue * 114)) / 1000
  end

  def convert_hexa_color_to_rgb(color)
    color = convert_to_hexa(color)
    [Integer("0x#{color[1..2]}"), Integer("0x#{color[3..4]}"), Integer("0x#{color[5..6]}")]
  end

  def convert_to_hexa(color)
    return color if color[0] == "#"

    CSS_COLOR_NAMES[color] || "#FFFFFF"
  end

  def motif_option_activated(motif, option_name)
    if motif.send("#{option_name}?")
      tag.span("Oui")
    else
      tag.span("désactivée", class: "fr-text-mention--grey")
    end
  end

  def motif_attribute_row(legend, arg_value = nil, hint: nil, margin: true, &block)
    value = block.present? ? capture(&block) : display_value_or_na_placeholder(arg_value)

    inner_tags = tag.span("#{legend} : ") + tag.span(value, class: "text-bold")

    if hint.present? && !arg_value&.include?("désactivée")
      inner_tags += tag.div(hint, class: "fr-hint-text")
    end

    tag.div(inner_tags, class: ("fr-mt-4w" if margin))
  end

  def available_slots_count(motif)
    if motif.collectif?
      motif.rdvs.collectif_and_available_for_reservation.count
    else
      policy_scope(PlageOuverture, policy_scope_class: Agent::PlageOuverturePolicy::Scope).joins(:motifs).where(
        organisation: current_organisation,
        motifs: { id: motif.id }
      ).in_range(Time.zone.now..).count
    end
  end

  # Les modales ciblées sont dans admin/motifs/form/_consignes_previews
  def motif_consigne_hint(attribute)
    text, button_label, modal_id = {
      restriction_for_rdv: [
        "Ce message s'affiche dans le parcours de prise de rendez-vous sous forme d’une modale à accepter par les usagers et participants.",
        "Voir un aperçu de la modale",
        "restriction-for-rdv-example-modal",
      ],
      instruction_for_rdv: [
        "Ce message s'affiche dans les e-mails de confirmation, de modification et de rappel, ainsi que sur la page du rendez-vous.",
        "Voir un aperçu de l’e-mail",
        "instruction-for-rdv-example-modal",
      ],
      custom_cancel_warning_message: [
        "Ce message s'affiche sous forme d’une modale de confirmation lorsque l’usager demande à annuler son rendez-vous.",
        "Voir un aperçu de la modale",
        "cancel-rdv-example-modal",
      ],
    }.fetch(attribute)

    safe_join([
                text,
                " ",
                tag.button(button_label, type: "button", class: "fr-link fr-link--xs", aria: { controls: modal_id }, data: { fr_opened: "false" }),
              ])
  end

  def auto_link_text(text)
    auto_link(simple_format(text, {}, wrapper_tag: "p"), html: { target: "_blank" })
  end
end
