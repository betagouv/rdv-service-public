if Rails.env.production?
  raise "L'anonymisation en masse est désactivée en production pour éviter les catastrophes"
end

Anonymizer.default_config.table_configs.each do |table_config|
  next unless ActiveRecord::Base.connection.table_exists?(table_config.table_name)

  Anonymizer::Table.new(table_config:).anonymize_records!
end

# Après anonymisation, une colonne texte vaut null (si elle était vide)
# ou une valeur unique par enregistrement : "[valeur unique anonymisée <id>]"
VALEUR_TEXTE_ANONYMISEE = "[valeur unique anonymisée %]".freeze

if User.where("last_name IS NOT NULL AND last_name NOT LIKE ?", VALEUR_TEXTE_ANONYMISEE).any?
  raise "Certains usagers n'ont pas été anonymisés !"
end

if Agent.where("last_name IS NOT NULL AND last_name NOT LIKE ?", VALEUR_TEXTE_ANONYMISEE).any?
  raise "Certains agents n'ont pas été anonymisés !"
end

if Prescripteur.where("first_name IS NOT NULL AND first_name NOT LIKE ?", VALEUR_TEXTE_ANONYMISEE).any?
  raise "Certains prescripteurs n'ont pas été anonymisés !"
end

if Receipt.where("content IS NOT NULL AND content NOT LIKE ?", VALEUR_TEXTE_ANONYMISEE).any?
  raise "Certains receipts n'ont pas été anonymisés !"
end
