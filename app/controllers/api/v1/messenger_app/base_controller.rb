module Api
  module V1
    module MessengerApp
      # JSON API for the messenger phone app. Requests carry "Authorization: Bearer <token>",
      # issued by SessionsController#create. No cookies or sessions are used.
      class BaseController < ActionController::API
        before_action :authenticate_messenger!

        rescue_from ActiveRecord::RecordInvalid do |error|
          render json: { errors: error.record.errors.full_messages }, status: :unprocessable_entity
        end

        rescue_from ActionController::ParameterMissing do |error|
          render json: { errors: [ error.message ] }, status: :bad_request
        end

        private

        attr_reader :current_api_token, :current_messenger

        def authenticate_messenger!
          @current_api_token = ApiToken.authenticate(bearer_token)
          return render_unauthorized if current_api_token.nil?

          user = current_api_token.user
          @current_messenger = user.messenger_profile if user.role_messenger?
          render json: { errors: [ "This login is not linked to a messenger" ] }, status: :forbidden if current_messenger.nil?
        end

        def bearer_token
          header = request.authorization.to_s
          header.start_with?("Bearer ") ? header.delete_prefix("Bearer ").strip : nil
        end

        def render_unauthorized
          render json: { errors: [ "Sign in again" ] }, status: :unauthorized
        end

        def messenger_json(messenger)
          {
            id: messenger.id,
            name: messenger.name,
            status: messenger.status,
            carrier: messenger.carrier&.name,
            location_updated_at: messenger.location_updated_at&.iso8601
          }
        end
      end
    end
  end
end
