module ConditionalAssociations
  extend ActiveSupport::Concern

  class_methods do
    # Le paramètre `include` permet de choisir les associations renvoyées.
    # S'il n'est pas utilisé, l'association est renvoyée seulement si `included_by_default` est vrai.
    def conditional_association(association_name, blueprint_class, included_by_default: true)
      field(association_name, if: ->(_field_name, _object, options) { options["include"].is_a?(Array) ? association_name.to_s.in?(options["include"]) : included_by_default }) do |object, _options|
        associated_object = object.public_send(association_name)
        if associated_object
          blueprint_class.render_as_hash(associated_object)
        end
      end
    end
  end
end
