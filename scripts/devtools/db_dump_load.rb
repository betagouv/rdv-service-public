#!/usr/bin/env ruby

DESC = "Charge un dump Postgres dans la base de développement Rails.".freeze

require "fileutils"
require "open3"
require "optparse"
require "shellwords"
require "tempfile"

DEFAULT_EXCEPT_TABLES = %w[versions good_jobs good_job_executions good_job_settings good_job_batches good_job_processes].freeze
USER_DATA_TABLES = %w[receipts users participations user_profiles referent_assignations annotations file_attentes].freeze
DATABASE_NAME = "rdv_service_public_dev".freeze

only_tables = []
except_tables = DEFAULT_EXCEPT_TABLES

parser = OptionParser.new do |opts|
  opts.banner = "#{DESC}.\nUsage:\n  #{$PROGRAM_NAME} <my_dump_file.pgsql> [options]\nOptions :"
  opts.on("--only-tables=a,b", Array, "Restaure les données de ces tables uniquement") { |list| only_tables = list }
  opts.on("--except-tables=a,b", Array, "restaure les données de toutes les tables sauf celles-ci (default: #{DEFAULT_EXCEPT_TABLES.join(',')})") { |list| except_tables = list }
  opts.on("--ignore-user-data", "évite de restaurer les données des tables contenant des données d'usagers : (#{USER_DATA_TABLES.join(',')})") { except_tables += USER_DATA_TABLES }
  opts.separator ""
  opts.separator "Le schéma est toujours entièrement restauré."
  opts.on("-h", "--help", "Show this message") do
    puts opts
    exit
  end
end

begin
  dump_name, *extra_args = parser.parse!
rescue OptionParser::ParseError => e
  abort e.message
end
abort "Arguments positionnels en trop : #{extra_args.join(' ')}" if extra_args.any?
abort "Il manque un argument positionnel pour le chemin du fichier de dump.\n#{parser}" if dump_name.nil?

def run!(command)
  puts "+ #{command}"
  abort "Échec de la commande : #{command}" unless system(command)
end

keep_line = lambda do |line|
  table = line[/TABLE DATA public (\S+)/, 1]
  next true if table.nil?

  listed_tables = only_tables.empty? ? except_tables : only_tables
  in_list = listed_tables.include?(table)
  only_tables.empty? ? !in_list : in_list
end

run!("bundle exec rails db:drop db:create")

listing, status = Open3.capture2("pg_restore", "-l", dump_name)
abort "Échec de la commande : pg_restore -l #{dump_name}" unless status.success?

Tempfile.create("db_dump_load") do |list_file|
  listing.each_line { |line| list_file.write(line) if keep_line.call(line) }
  list_file.flush
  run!("pg_restore --clean --if-exists --no-owner --no-privileges --dbname #{DATABASE_NAME} #{Shellwords.escape(dump_name)} --jobs 4 -L #{list_file.path}")
end

FileUtils.rm_f(dump_name) # on supprime le dump pour éviter de le garder stocké par oubli

run!("bundle exec rails db:environment:set")

# Si vous avez besoin de débugger et que l'anonymisation complète vous bloque,
# vous devez au moins anonymiser les données usager avec :
# bundle exec rails runner scripts/devtools/anonymize_user_data.rb
run!("bundle exec rails runner scripts/devtools/anonymize_database.rb")
