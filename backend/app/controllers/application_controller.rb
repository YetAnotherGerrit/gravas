class ApplicationController < ActionController::API
  include ActionController::Cookies
  include ActionController::RequestForgeryProtection
  include Localized
  include Authentication

  protect_from_forgery with: :exception
  # config.action_controller.allow_forgery_protection only reaches
  # ActionController::Base; mirror it here (it is false in the test env).
  self.allow_forgery_protection = Rails.configuration.action_controller.allow_forgery_protection != false
end
