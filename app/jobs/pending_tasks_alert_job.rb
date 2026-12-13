# Tells available messengers about tasks that are still unassigned.
#
# PendingTasksAlert existed but nothing ever sent it. This job sends it for pending tasks that
# have had no messenger for at least UNASSIGNED_FOR, so a task created a minute ago doesn't
# trigger an alert before anyone had a chance to pick it up. Email/SMS preferences and quiet
# hours are respected by the notification layer.
class PendingTasksAlertJob < ApplicationJob
  queue_as :default

  UNASSIGNED_FOR = 15.minutes
  MAX_TASKS = 10

  def perform
    tasks = Task.pending.published.where(messenger_id: nil)
                .where(created_at: ..UNASSIGNED_FOR.ago)
                .order(:created_at).limit(MAX_TASKS).to_a
    return 0 if tasks.empty?

    messengers = Messenger.available.to_a
    return 0 if messengers.empty?

    NotificationService.notify_available_messengers_about_pending_tasks(messengers, tasks)
    tasks.size
  end
end
