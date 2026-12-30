# rubocop:disable all

# This is an override of the default concern : DeviseTokenAuth::Concerns::UserOmniauthCallbacks
# See: devise_token_auth-1.3.0/app/models/devise_token_auth/concerns/user_omniauth_callbacks.rb
# Changes :
# - Add `&& !is_an_intervenant?` condition to the included validations
# - Remove #sync_uid method because uid is an alias and not a db column
module Agent::CustomDeviseTokenAuthUserOmniauthCallbacks
  extend ActiveSupport::Concern

  included do
    # La colonne uid sera supprimée dans une migration ultérieure.
    # DeviseTokenAuth a besoin d'un attribut uid, qui a toujours la même valeur que l'email.
    self.ignored_columns += %w[uid]
    alias_attribute :uid, :email

    validates :email, presence: true, if: lambda { uid_and_provider_defined? && email_provider? && !is_an_intervenant? }
    validates :email, :devise_token_auth_email => true, allow_nil: true, allow_blank: true, if: lambda { uid_and_provider_defined? && email_provider? && !is_an_intervenant? }
    validates_presence_of :uid, if: lambda { uid_and_provider_defined? && !email_provider? && !is_an_intervenant? }

    # only validate unique emails among email registration users
    validates :email, uniqueness: { case_sensitive: false, scope: :provider }, on: :create, if: lambda { uid_and_provider_defined? && email_provider? && !is_an_intervenant? }
  end

  def is_an_intervenant?
    # Intervenant is an agent with no email and only one role in one organisation (validation in AgentRole model)
    # TODO: Avoir une réflexion globale sur l'authentification des agents et des users.
    # TODO: Penser à la mise en place de nouveaux models UserAccount et AgentAccount
    @is_an_intervenant ||= roles.present? && roles.one? && roles.first.access_level == "intervenant"
  end

  protected

  def password_required?
    super && !is_an_intervenant?
  end

  def email_required?
    # Cette méthode est aussi implémentée par Devise::Models::Validatable, et utilisée pour vérifier les confirmations de mot de passe
    super && !is_an_intervenant?
  end

  def uid_and_provider_defined?
    defined?(provider) && defined?(uid)
  end

  def email_provider?
    provider == 'email'
  end
end
