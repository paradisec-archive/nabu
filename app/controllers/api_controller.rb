# Used for Machine to Machine Oauth access which is based on scopes
class ApplicationUser
  attr_reader :application, :scopes

  def initialize(application, scopes = [])
    @application = application
    @scopes = scopes
  end

  def admin?
    scopes.include?('admin')
  end

  def time_zone
    'Sydney'
  end

  def email
    "#{application.id}-#{application.name}@paradisec.org.au"
  end

  def id
    "application_#{application.id}"
  end

  def to_key
    key = respond_to?(:id) && id
    key ? Array(key) : nil
  end

  def terms_accepted?
    true
  end

  def nabu_access?
    true
  end

  def contact_only?
    false
  end

  def authenticatable_salt
  end

  # Mimic user interface if needed
  # def persisted?
  #   true
  # end
end

class ApiController < ApplicationController
  skip_before_action :authenticate_user!
  skip_before_action :require_nabu_access
  skip_before_action :verify_authenticity_token

  prepend_before_action :doorkeeper_authorize_optional
  prepend_before_action :set_current_user

  private

  def doorkeeper_authorize_optional
    # We still want to proceed if there's no token, so we can have public endpoints
    if doorkeeper_token
      doorkeeper_authorize!
    end
  end

  def enforce_terms_acceptance
    return unless current_user
    return if current_user.admin? || current_user.contact_only? || current_user.terms_accepted?

    render json: { error: 'You must accept the terms and conditions' }, status: :forbidden
  end

  def set_current_user
    return if current_user

    # They have  browser session
    @current_user ||= if !doorkeeper_token
      nil
    elsif doorkeeper_token.resource_owner_id
      # Regular user authentication
      User.find_by(id: doorkeeper_token[:resource_owner_id])&.then { |user| user if user.active_for_authentication? }
    else
      ApplicationUser.new(doorkeeper_token.application, doorkeeper_token.scopes.to_a)
    end
  end
end
