module Api
  module V1
    module MessengerApp
      class LocationsController < BaseController
        # POST /api/v1/messenger/location { latitude, longitude, accuracy, recorded_at }
        def create
          current_messenger.update_location!(
            latitude: params.require(:latitude),
            longitude: params.require(:longitude),
            accuracy: params[:accuracy],
            recorded_at: params[:recorded_at]
          )
          render json: { location_updated_at: current_messenger.location_updated_at&.iso8601 }, status: :created
        rescue ArgumentError, TypeError => e
          render json: { errors: [ e.message ] }, status: :unprocessable_entity
        end
      end
    end
  end
end
