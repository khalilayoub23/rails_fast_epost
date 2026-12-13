package com.fastepost.messenger

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/** Receives the server's pushes. Runs on a background thread. */
class PushService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        PushRegistrar.send(applicationContext, token)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        when (data["type"]) {
            // The server saw no recent position: answer silently, the messenger does nothing.
            "location_request" -> {
                if (Prefs(this).isSignedIn) LocationUploader.uploadCurrent(applicationContext)
            }
            "pending_tasks" -> Notifier.show(
                this,
                Notifier.ID_PENDING_TASKS,
                MessengerApp.CHANNEL_PENDING_TASKS,
                data["title"] ?: message.notification?.title ?: getString(R.string.channel_pending_tasks),
                data["body"] ?: message.notification?.body ?: ""
            )
            else -> message.notification?.let {
                Notifier.show(this, Notifier.ID_PENDING_TASKS, MessengerApp.CHANNEL_PENDING_TASKS, it.title ?: "", it.body ?: "")
            }
        }
    }
}
