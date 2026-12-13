package com.fastepost.messenger

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.ProgressBar
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class LoginActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_login)

        val prefs = Prefs(this)
        val serverUrl = findViewById<EditText>(R.id.server_url)
        val email = findViewById<EditText>(R.id.email)
        val password = findViewById<EditText>(R.id.password)
        val error = findViewById<TextView>(R.id.error)
        val signIn = findViewById<Button>(R.id.sign_in)
        val progress = findViewById<ProgressBar>(R.id.progress)

        serverUrl.setText(prefs.serverUrl)

        signIn.setOnClickListener {
            val url = serverUrl.text.toString().trim().trimEnd('/')
            val emailValue = email.text.toString().trim()
            val passwordValue = password.text.toString()
            error.visibility = View.GONE
            signIn.isEnabled = false
            progress.visibility = View.VISIBLE

            lifecycleScope.launch {
                val result = withContext(Dispatchers.IO) {
                    runCatching { ApiClient(url, null).signIn(emailValue, passwordValue, "${Build.MANUFACTURER} ${Build.MODEL}") }
                }
                progress.visibility = View.GONE
                signIn.isEnabled = true
                result.onSuccess { (token, name) ->
                    prefs.serverUrl = url
                    prefs.apiToken = token
                    prefs.messengerName = name
                    PushRegistrar.register(this@LoginActivity)
                    startActivity(Intent(this@LoginActivity, MainActivity::class.java))
                    finish()
                }.onFailure {
                    error.text = it.message ?: "Sign-in failed"
                    error.visibility = View.VISIBLE
                }
            }
        }
    }
}
