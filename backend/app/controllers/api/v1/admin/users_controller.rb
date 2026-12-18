module Api
  module V1
    module Admin
      class UsersController < BaseController
        PER_PAGE = 50

        def index
          users = User.active.includes(identities: :forge_instance).order(:id)
          if params[:q].present?
            q = "%#{User.sanitize_sql_like(params[:q].to_s.downcase)}%"
            users = users.where("LOWER(users.name) LIKE :q OR users.id IN (SELECT user_id FROM identities WHERE LOWER(login) LIKE :q)", q:)
          end
          page = [ params[:page].to_i, 1 ].max
          total = users.count
          render json: {
            users: users.offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { user_json(it) },
            page:, per_page: PER_PAGE, total:
          }
        end

        def update
          user = User.active.find(params[:id])
          admin = ActiveModel::Type::Boolean.new.cast(params.require(:user).require(:instance_admin))

          if !admin && user.instance_admin? && User.instance_admins.count <= 1
            return render_error(:last_admin, :unprocessable_content)
          end

          if admin != user.instance_admin?
            user.update!(instance_admin: admin)
            audit!(admin ? "admin.granted" : "admin.revoked", subject: user, reason: "admin")
          end
          render json: { user: user_json(user) }
        end
      end
    end
  end
end
