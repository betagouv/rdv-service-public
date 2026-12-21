# rubocop:disable Style/OneClassPerFile
# je préfère réunir ici les deux classes qui marchent ensemble que respecter cette regle de lint

# À inclure dans un modèle ActiveRecord + appeler `paper_trail_mask :context`
module PaperTrailMaskable
  extend ActiveSupport::Concern

  class_methods do
    def paper_trail_mask(*attributes)
      @paper_trail_masked_attributes = paper_trail_masked_attributes.union(attributes.map(&:to_s))
    end

    def paper_trail_masked_attributes
      @paper_trail_masked_attributes ||= []
    end
  end
end

# Prépendé à PaperTrail::Events::Base (voir config/initializers/paper_trail.rb)
module PaperTrailMask
  MASKED_VALUE = "[masqué]".freeze

  private

  def prepare_object_changes(changes)
    paper_trail_masked_attribute_names.each do |attribute|
      changes[attribute]&.map! { paper_trail_mask_value(it) }
    end
    super
  end

  def object_attrs_for_paper_trail(is_touch)
    attrs = super
    paper_trail_masked_attribute_names.each do |attribute|
      attrs[attribute] = paper_trail_mask_value(attrs[attribute]) if attrs.key?(attribute)
    end
    attrs
  end

  def paper_trail_masked_attribute_names
    return [] unless @record.class.respond_to?(:paper_trail_masked_attributes)

    @record.class.paper_trail_masked_attributes
  end

  def paper_trail_mask_value(value)
    value.present? ? MASKED_VALUE : value
  end
end

# rubocop:enable Style/OneClassPerFile
