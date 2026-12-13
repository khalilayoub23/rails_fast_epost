module Api
  module V1
    module MessengerApp
      class StatusesController < BaseController
        # PATCH /api/v1/messenger/status { on_duty: true|false }
        def update
          on_duty = ActiveModel::Type::Boolean.new.cast(params.require(:on_duty))
          on_duty ? current_messenger.go_on_duty! : current_messenger.go_off_duty!
          render json: { messenger: messenger_json(current_messenger) }
        end
      end
    end
  end
end
