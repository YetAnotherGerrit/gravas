module Authentication
  extend ActiveSupport::Concern

  private

  def current_user
    return @current_user if defined?(@current_user)
    @current_user = session[:user_id] && User.active.find_by(id: session[:user_id])
  end

  def log_in(user)
    setup = session[:setup_authorized] && Setup.required?
    reset_session # prevents session fixation
    session[:user_id] = user.id
    session[:setup_authorized] = true if setup
  end

  def setup_authorized?
    session[:setup_authorized].present? && Setup.required?
  end
end
