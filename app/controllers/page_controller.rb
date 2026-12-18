class PageController < ApplicationController
  skip_before_action :authenticate_user!, only: %i[contact glossary apidoc]
  skip_before_action :require_nabu_access, only: %i[contact glossary apidoc]

  def dashboard
    @page_title = 'Nabu - Dashboard'
    @name = current_user.name

    collections = Collection.includes(:collection_permissions).where(id: dashboard_collection_ids)
    collections = if Collection.column_names.include?(params[:sort])
                    direction = params[:direction] == 'asc' ? 'asc' : 'desc'
                    collections.order("#{params[:sort]} #{direction}")
    else
                    collections.order('created_at desc')
    end
    @num_collections = collections.count
    @collections = collections.page(params[:collections_page]).per(params[:collections_per_page])

    items = Item.includes(:collection, :item_permissions, :collection_grant_permissions)
      .where(id: dashboard_item_ids).order(:updated_at)
    @num_items = items.count
    @items = items.page(params[:items_page]).per(params[:items_per_page])

    @comments = Comment.owned_by(current_user)
    @num_comments = @comments.count

    @comments_left = Comment.where(commentable: Item.reported_to(current_user)).includes(:owner, commentable: :collection)
    @num_comments_left = @comments_left.count

    item_counts = Item.group(:collection_id).count
    @coordinates = @collections.map { |c| c.center_coordinate(item_counts) }.compact
    @north_limit = @coordinates.pluck(:lat).max
    @south_limit = @coordinates.pluck(:lat).min
    @east_limit  = @coordinates.pluck(:lng).max
    @west_limit  = @coordinates.pluck(:lng).min
    @content = render_to_string partial: 'page/infowindow', formats: [:html]
  end

  def glossary
    @page_title = 'Nabu - Glossary'
    @universities = University.all
    @funding_bodies = FundingBody.all
  end

  def apidoc
    @page_title = 'Nabu - API Documentation'
  end

  def contact
    @page_title = 'Nabu - Contact'
  end

  private

  # Admins can read everything, so their dashboard lists the records they are named on instead.
  def dashboard_collection_ids
    return Collection.where('collector_id = :id OR operator_id = :id', id: current_user.id).select(:id) if current_user.admin?

    current_user.permissions.on(Collection).select(:grantable_id)
  end

  def dashboard_item_ids
    return Item.where(collector_id: current_user.id).select(:id) if current_user.admin?

    current_user.permissions.on(Item).select(:grantable_id)
  end
end
