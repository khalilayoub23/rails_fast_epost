module Api
  module V1
    module MessengerApp
      class ProfilesController < BaseController
        # GET /api/v1/messenger/me
        def show
          render json: { messenger: messenger_json(current_messenger) }
        end
      end
    end
  end
end
