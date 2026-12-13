package com.fastepost.messenger

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.text.format.DateUtils
import android.widget.Button
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.SwitchCompat
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : AppCompatActivity() {
    private lateinit var prefs: Prefs
    private lateinit var onDutySwitch: SwitchCompat
    private lateinit var locationStatus: TextView
    private lateinit var tasksView: TextView

    // Step 1: position while the app is in use (and notifications on Android 13+).
    private val foregroundPermissions = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        if (LocationUploader.hasLocationPermission(this)) askForBackgroundLocation() else setDuty(false)
    }

    // Step 2: "Allow all the time", asked on its own as Android requires.
    private val backgroundPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        setDuty(true)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = Prefs(this)
        if (!prefs.isSignedIn) {
            startActivity(Intent(this, LoginActivity::class.java))
            finish()
            return
        }
        setContentView(R.layout.activity_main)

        findViewById<TextView>(R.id.name).text = prefs.messengerName.orEmpty()
        onDutySwitch = findViewById(R.id.on_duty)
        locationStatus = findViewById(R.id.location_status)
        tasksView = findViewById(R.id.tasks)

        findViewById<TextView>(R.id.push_status).text =
            if (PushRegistrar.isAvailable(this)) "" else getString(R.string.push_off)

        onDutySwitch.isChecked = prefs.onDuty
        onDutySwitch.setOnCheckedChangeListener { _, checked ->
            if (checked) startDutyFlow() else setDuty(false)
        }
        findViewById<Button>(R.id.refresh).setOnClickListener { loadTasks() }
        findViewById<Button>(R.id.sign_out).setOnClickListener { signOut() }

        PushRegistrar.register(this)
        // Reopening the app after a restart picks location sharing back up.
        if (prefs.onDuty && LocationUploader.hasLocationPermission(this)) LocationTrackingService.start(this)
    }

    override fun onResume() {
        super.onResume()
        if (!::prefs.isInitialized || !prefs.isSignedIn) return
        showLocationStatus()
        loadTasks()
    }

    private fun startDutyFlow() {
        val permissions = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        if (Build.VERSION.SDK_INT >= 33) permissions += Manifest.permission.POST_NOTIFICATIONS
        if (LocationUploader.hasLocationPermission(this)) askForBackgroundLocation()
        else foregroundPermissions.launch(permissions.toTypedArray())
    }

    private fun askForBackgroundLocation() {
        if (LocationUploader.hasBackgroundPermission(this)) {
            setDuty(true)
            return
        }
        AlertDialog.Builder(this)
            .setTitle(R.string.background_location_title)
            .setMessage(R.string.background_location_text)
            .setPositiveButton(R.string.continue_label) { _, _ ->
                backgroundPermission.launch(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
            }
            // Sharing still works while the app is open or the duty notification shows.
            .setNegativeButton(android.R.string.cancel) { _, _ -> setDuty(true) }
            .setCancelable(false)
            .show()
    }

    private fun setDuty(onDuty: Boolean) {
        prefs.onDuty = onDuty
        if (onDutySwitch.isChecked != onDuty) onDutySwitch.isChecked = onDuty
        if (onDuty) LocationTrackingService.start(this) else LocationTrackingService.stop(this)

        lifecycleScope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { prefs.api().setOnDuty(onDuty) } }
            result.onFailure { handleError(it) }
            showLocationStatus()
        }
    }

    private fun showLocationStatus() {
        val sentAt = prefs.lastLocationSentAt
        val sharing = if (prefs.onDuty) "Sharing your location." else "Not sharing your location."
        locationStatus.text = if (sentAt > 0) {
            "$sharing Last sent ${DateUtils.getRelativeTimeSpanString(sentAt)}."
        } else {
            sharing
        }
    }

    private fun loadTasks() {
        lifecycleScope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { prefs.api().tasks() } }
            result.onSuccess { lists ->
                val text = StringBuilder()
                text.append("Your tasks (${lists.assigned.size})\n")
                lists.assigned.forEach { text.append("• ${it.barcode}  ${it.status.replace('_', ' ')}  ${it.target.orEmpty()}\n") }
                text.append("\nWaiting for a messenger (${lists.waiting.size})\n")
                lists.waiting.forEach { text.append("• ${it.barcode}  ${it.target.orEmpty()}\n") }
                tasksView.text = text.toString()
            }.onFailure { handleError(it) }
        }
    }

    private fun signOut() {
        val pushToken = prefs.pushToken
        lifecycleScope.launch {
            withContext(Dispatchers.IO) { runCatching { prefs.api().setOnDuty(false); prefs.api().signOut(pushToken) } }
            LocationTrackingService.stop(this@MainActivity)
            prefs.signOutLocally()
            startActivity(Intent(this@MainActivity, LoginActivity::class.java))
            finish()
        }
    }

    private fun handleError(error: Throwable) {
        if (error is ApiException && error.unauthorized) {
            Notifier.handleSignedOut(this)
            startActivity(Intent(this, LoginActivity::class.java))
            finish()
        } else {
            tasksView.text = error.message ?: "Could not reach the server"
        }
    }
}
