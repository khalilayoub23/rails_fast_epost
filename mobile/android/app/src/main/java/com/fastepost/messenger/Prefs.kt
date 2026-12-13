package com.fastepost.messenger

import android.content.Context

/** App-private storage for the sign-in and duty state. */
class Prefs(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("fast_epost", Context.MODE_PRIVATE)

    var serverUrl: String
        get() = prefs.getString("server_url", null) ?: BuildConfig.DEFAULT_SERVER_URL
        set(value) = prefs.edit().putString("server_url", value).apply()

    var apiToken: String?
        get() = prefs.getString("api_token", null)
        set(value) = prefs.edit().putString("api_token", value).apply()

    var messengerName: String?
        get() = prefs.getString("messenger_name", null)
        set(value) = prefs.edit().putString("messenger_name", value).apply()

    var onDuty: Boolean
        get() = prefs.getBoolean("on_duty", false)
        set(value) = prefs.edit().putBoolean("on_duty", value).apply()

    var pushToken: String?
        get() = prefs.getString("push_token", null)
        set(value) = prefs.edit().putString("push_token", value).apply()

    var lastLocationSentAt: Long
        get() = prefs.getLong("last_location_sent_at", 0L)
        set(value) = prefs.edit().putLong("last_location_sent_at", value).apply()

    val isSignedIn: Boolean
        get() = !apiToken.isNullOrBlank() && serverUrl.isNotBlank()

    fun signOutLocally() {
        prefs.edit()
            .remove("api_token")
            .remove("messenger_name")
            .putBoolean("on_duty", false)
            .apply()
    }

    fun api(): ApiClient = ApiClient(serverUrl, apiToken)
}
