class VersionsController < ApplicationController
  ADMIN_ONLY_ATTRIBUTES = %w[private collection_id identifier].freeze

  def revert
    @version = PaperTrail::Version.find(params[:id])

    raise CanCan::AccessDenied unless @version.whodunnit == current_user.id.to_s

    model = @version.reify
    raise ActiveRecord::RecordNotFound unless model

    unless current_user.admin?
      live = model.class.find_by(id: model.id)
      raise CanCan::AccessDenied unless live

      authorize! :update, live
      keep_admin_only_attributes(model, live)
    end

    model.save!
    if model.class == Item
      location = [model.collection, model]
    else
      location = model
    end
    redirect_to location, notice: "Undid #{@version.event}"
  end

  private

  def keep_admin_only_attributes(model, live)
    ADMIN_ONLY_ATTRIBUTES.each do |attribute|
      model[attribute] = live[attribute] if model.has_attribute?(attribute)
    end
  end
end
