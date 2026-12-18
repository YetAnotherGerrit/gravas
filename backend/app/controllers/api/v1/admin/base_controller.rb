module Api
  module V1
    module Admin
      class BaseController < Api::V1::BaseController
        include ApiJson
        before_action :require_instance_admin!
      end
    end
  end
end
