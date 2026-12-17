class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  # allow_browser versions: :modern
  # NOTE: nabu needs to support old browsers due to regional context

  before_action :authenticate_user!, unless: :devise_controller?
  before_action :store_user_location!, if: :storable_location?
  before_action :set_timezone
  before_action :set_access_headers
  before_action :set_sentry_user
  before_action :validate_per_page_param
  before_action :set_paper_trail_whodunnit
  before_action :enforce_terms_acceptance
  before_action :require_nabu_access, unless: :devise_controller?

  private

  ##########
  # For Active Admin
  ##########

  def authenticate_admin_user!
    redirect_to new_user_session_path unless current_user&.admin?
  end

  def current_admin_user
    current_user
  end

  ##########
  # Devise redirect after login
  ##########

  def after_sign_in_path_for(resource)
    stored_location_for(resource) || root_path
  end

  ##########
  # CanCan
  ##########

  rescue_from CanCan::AccessDenied do |exception|
    respond_to do |format|
      format.json do
        if current_user
          head :forbidden
        else
          head :unauthorized
        end
      end
      format.any do
        if current_user
          redirect_to root_url, alert: exception.message
        else
          store_location_for(:user, request.fullpath) if storable_location?
          redirect_to new_user_session_url, alert: exception.message
        end
      end
    end
  end

  ##########
  # Before Actions
  ##########

  # Its important that the location is NOT stored if:
  # - The request method is not GET (non idempotent)
  # - The request is handled by a Devise controller such as Devise::SessionsController as that could cause an
  #    infinite redirect loop.
  # - The request is an Ajax request as this can lead to very unexpected behaviour.
  def storable_location?
    request.get? && is_navigational_format? && !devise_controller? && !request.xhr? && !controller_name.in?(%w[terms])
  end

  def store_user_location!
    store_location_for(:user, request.fullpath)
  end

  def set_timezone
    Time.zone = current_user.time_zone if current_user
  end

  def set_access_headers
    headers['Access-Control-Allow-Origin'] = '*'
    headers['Access-Control-Allow-Methods'] = 'POST, PUT, DELETE, GET, OPTIONS'
    headers['Access-Control-Request-Method'] = '*'
    headers['Access-Control-Allow-Headers'] = 'Origin, X-Requested-With, Content-Type, Accept, Authorization'
  end

  def set_sentry_user
    Sentry.set_user(id: current_user.id, email: current_user.email) if current_user
  end

  def enforce_terms_acceptance
    return unless current_user
    return if current_user.admin? || current_user.terms_accepted?
    return if devise_controller? || controller_name == 'terms'

    respond_to do |format|
      format.json { render json: { error: 'You must accept the terms and conditions' }, status: :forbidden }
      format.html do
        store_location_for(:user, request.fullpath) if storable_location?
        redirect_to terms_path
      end
    end
  end

  def require_nabu_access
    return unless current_user
    return if current_user.nabu_access?

    respond_to do |format|
      format.html { redirect_to oni_location, allow_other_host: true }
      format.any { head :forbidden }
    end
  end

  def oni_location
    path = request.path_parameters
    collection_identifier = path[:collection_id] || (controller_name == 'collections' && path[:id])
    item_identifier = controller_name == 'items' ? path[:id] : path[:item_id]

    return helpers.oni_item_url(collection_identifier, item_identifier) if collection_identifier.present? && item_identifier.present?
    return helpers.oni_collection_url(collection_identifier) if collection_identifier.present?

    Rails.application.config.oni_url
  end

  def validate_per_page_param
    fields = %i[per_page items_page page files_per_page]
    fields.each do |name|
      next unless params[name]

      begin
        params[name] = params[name].to_i
      rescue StandardError
        params.delete(name)
        next
      end

      params[name] = 1000 if params[name] && params[name] > 1000

      params.delete(name) if params[name].zero?
    end
  end

  ############
  # used by collections_controller and items_controller for creating Collectors and Agents
  ############
  def create_contact(name)
    name = name.gsub(/^NEWCONTACT:/, '')

    last_space = name.rindex(' ')
    if last_space
      first_name = name[0..last_space - 1]
      last_name = name[last_space + 1..]
    else
      first_name = name
    end

    contact = User.where(first_name:, last_name:).first
    contact = User.create!(first_name:, last_name:, contact_only: true) if contact.nil?

    contact.id
  end
end
