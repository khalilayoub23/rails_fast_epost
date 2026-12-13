module Api
  module V1
    module MessengerApp
      class TasksController < BaseController
        WAITING_LIMIT = 20

        # GET /api/v1/messenger/tasks
        # assigned: the messenger's open tasks. waiting: published tasks no messenger has taken yet,
        # the same ones the pending-task push is about. Waiting tasks show no customer details.
        def index
          assigned = current_messenger.active_tasks.order(:delivery_time).limit(50)
          waiting = Task.pending.where(published: true, messenger_id: nil).order(:created_at).limit(WAITING_LIMIT)

          render json: {
            assigned: assigned.map { |task| task_json(task).merge(customer_name: task.customer&.name) },
            waiting: waiting.map { |task| task_json(task) }
          }
        end

        private

        def task_json(task)
          {
            id: task.id,
            barcode: task.barcode,
            status: task.status,
            package_type: task.package_type,
            start: task.start,
            target: task.target,
            delivery_time: task.delivery_time&.iso8601
          }
        end
      end
    end
  end
end
