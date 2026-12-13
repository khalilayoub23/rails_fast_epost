module Api
  module V1
    module MessengerApp
      class DevicesController < BaseController
        # POST /api/v1/messenger/devices { token, platform, app_version }
        def create
          MessengerDevice.register!(
            messenger: current_messenger,
            token: params.require(:token),
            platform: params[:platform],
            app_version: params[:app_version]
          )
          head :created
        end

        # DELETE /api/v1/messenger/devices { token }
        def destroy
          current_messenger.devices.where(token: params.require(:token)).destroy_all
          head :no_content
        end
      end
    end
  end
end
