package com.fastepost.messenger

import android.content.Context
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import kotlin.concurrent.thread

object PushRegistrar {
    private const val TAG = "PushRegistrar"

    /** False when the app was built without the Firebase config file. */
    fun isAvailable(context: Context): Boolean =
        BuildConfig.PUSH_ENABLED && FirebaseApp.getApps(context).isNotEmpty()

    /** Fetches this phone's push token and sends it to the server. */
    fun register(context: Context) {
        val appContext = context.applicationContext
        if (!isAvailable(appContext)) return
        FirebaseMessaging.getInstance().token
            .addOnSuccessListener { token -> thread { send(appContext, token) } }
            .addOnFailureListener { Log.w(TAG, "No push token: ${it.message}") }
    }

    /** Blocking. */
    fun send(context: Context, token: String) {
        val prefs = Prefs(context)
        prefs.pushToken = token
        if (!prefs.isSignedIn) return
        try {
            prefs.api().registerDevice(token, BuildConfig.VERSION_NAME)
        } catch (e: ApiException) {
            if (e.unauthorized) Notifier.handleSignedOut(context) else Log.w(TAG, "Register refused: ${e.message}")
        } catch (e: Exception) {
            Log.w(TAG, "Register failed: ${e.message}")
        }
    }
}
