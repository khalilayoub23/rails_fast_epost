package com.fastepost.messenger

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.CancellationTokenSource
import com.google.android.gms.tasks.Tasks
import java.time.Instant
import java.util.concurrent.TimeUnit

object LocationUploader {
    private const val TAG = "LocationUploader"

    fun hasLocationPermission(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun hasBackgroundPermission(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** Sends one position to the server. Blocking: call it off the main thread. */
    fun upload(context: Context, location: Location) {
        val prefs = Prefs(context)
        if (!prefs.isSignedIn) return
        try {
            prefs.api().uploadLocation(
                location.latitude,
                location.longitude,
                if (location.hasAccuracy()) location.accuracy else null,
                Instant.ofEpochMilli(location.time).toString()
            )
            prefs.lastLocationSentAt = System.currentTimeMillis()
        } catch (e: ApiException) {
            if (e.unauthorized) Notifier.handleSignedOut(context) else Log.w(TAG, "Upload refused: ${e.message}")
        } catch (e: Exception) {
            Log.w(TAG, "Upload failed: ${e.message}")
        }
    }

    /**
     * Answers the server's silent location request: reads the current position and uploads it.
     * Blocking, with a time limit that fits inside a push message's processing window.
     */
    @Suppress("MissingPermission")
    fun uploadCurrent(context: Context) {
        if (!hasLocationPermission(context)) {
            Notifier.show(
                context, Notifier.ID_LOCATION_NEEDED, MessengerApp.CHANNEL_ACCOUNT,
                context.getString(R.string.location_needed_title), context.getString(R.string.location_needed_text)
            )
            return
        }
        val client = LocationServices.getFusedLocationProviderClient(context)
        val cancellation = CancellationTokenSource()
        val location = try {
            Tasks.await(client.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, cancellation.token), 15, TimeUnit.SECONDS)
                ?: Tasks.await(client.lastLocation, 3, TimeUnit.SECONDS)
        } catch (e: Exception) {
            cancellation.cancel()
            Log.w(TAG, "Could not read the position: ${e.message}")
            runCatching { Tasks.await(client.lastLocation, 3, TimeUnit.SECONDS) }.getOrNull()
        }
        if (location != null) upload(context, location)
    }
}
