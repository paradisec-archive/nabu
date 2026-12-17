class UsersController < ApplicationController
  load_and_authorize_resource

  respond_to :json

  def index
    # Grant pickers (exclude_contacts) only offer real, confirmed users; contacts can never hold a grant.
    # Attribution pickers (collector/operator) still include contacts.
    @users =
      if params[:exclude_contacts]
        @users.where(contact_only: false).where.not(confirmed_at: nil)
      else
        @users.where(contact_only: true).or(User.where(contact_only: false).where.not(confirmed_at: nil))
      end
    @users = @users.order('first_name, last_name')
    match = "%#{params[:q]}%"
    searched = current_user.admin? ? %i[first_name last_name address address2 country email] : %i[first_name last_name]
    @users = searched.map { |column| @users.where(User.arel_table[column].matches(match)) }.reduce(:or)

    @users = @users.limit(100)

    render json: { results: @users.map { |u| { value: u.id, label: u.display_label } } }
  end

  def show
    @user = User.find params[:id]

    render json: { value: @user.id, label: @user.display_label }
  end
end
