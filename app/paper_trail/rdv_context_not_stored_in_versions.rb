module RdvContextNotStoredInVersions
  private

  def prepare_object_changes(changes)
    if @record.is_a?(Rdv)
      changes["context"]&.map! { masque(it) }
    end
    super
  end

  def object_attrs_for_paper_trail(is_touch)
    attrs = super
    attrs["context"] = masque(attrs["context"]) if @record.is_a?(Rdv) && attrs.key?("context")
    attrs
  end

  def masque(value)
    value.present? ? "[masqué]" : value
  end
end
