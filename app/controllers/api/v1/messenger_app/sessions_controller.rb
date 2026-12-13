module Api
  module V1
    module MessengerApp
      class SessionsController < BaseController
        skip_before_action :authenticate_messenger!, only: :create
        rate_limit to: 10, within: 5.minutes, only: :create,
          with: -> { render json: { errors: [ "Too many sign-in attempts. Try again in a few minutes." ] }, status: :too_many_requests }

        # POST /api/v1/messenger/session { email, password, device_name }
        def create
          user = User.find_for_authentication(email: params[:email].to_s.strip.downcase)
          messenger = user&.messenger_profile if user&.role_messenger?

          unless messenger && user.valid_password?(params[:password].to_s)
            return render json: { errors: [ "Wrong email or password, or this login is not set up for the messenger app" ] },
              status: :unauthorized
          end

          _token, raw = ApiToken.issue!(user: user, name: params[:device_name])
          render json: { token: raw, messenger: messenger_json(messenger) }, status: :created
        end

        # DELETE /api/v1/messenger/session { device_token }
        # Signs this phone out: the bearer token stops working and the phone gets no more pushes.
        def destroy
          if params[:device_token].present?
            current_messenger.devices.where(token: params[:device_token]).destroy_all
          end
          current_api_token.revoke!
          head :no_content
        end
      end
    end
  end
end
