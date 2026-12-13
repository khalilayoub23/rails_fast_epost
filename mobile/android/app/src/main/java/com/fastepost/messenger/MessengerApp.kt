package com.fastepost.messenger

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager

class MessengerApp : Application() {
    override fun onCreate() {
        super.onCreate()
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_PENDING_TASKS, getString(R.string.channel_pending_tasks), NotificationManager.IMPORTANCE_HIGH)
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_TRACKING, getString(R.string.channel_tracking), NotificationManager.IMPORTANCE_LOW)
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ACCOUNT, getString(R.string.channel_account), NotificationManager.IMPORTANCE_DEFAULT)
        )
    }

    companion object {
        const val CHANNEL_PENDING_TASKS = "pending_tasks"
        const val CHANNEL_TRACKING = "location_tracking"
        const val CHANNEL_ACCOUNT = "account"
    }
}
