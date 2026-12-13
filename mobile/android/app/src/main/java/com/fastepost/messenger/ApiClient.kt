package com.fastepost.messenger

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

class ApiException(val status: Int, message: String) : IOException(message) {
    val unauthorized: Boolean get() = status == 401 || status == 403
}

data class TaskItem(val barcode: String, val status: String, val target: String?, val deliveryTime: String?)
data class TaskLists(val assigned: List<TaskItem>, val waiting: List<TaskItem>)

/** Blocking client for /api/v1/messenger. Call it off the main thread. */
class ApiClient(baseUrl: String, private val token: String?) {
    private val base = baseUrl.trim().trimEnd('/')

    init {
        require(base.startsWith("https://")) { "The server address must start with https://" }
    }

    /** Returns the bearer token and the messenger's name. */
    fun signIn(email: String, password: String, deviceName: String): Pair<String, String> {
        val body = JSONObject()
            .put("email", email)
            .put("password", password)
            .put("device_name", deviceName)
        val json = request("POST", "/session", body, authenticated = false)
        return json.getString("token") to json.getJSONObject("messenger").getString("name")
    }

    fun signOut(deviceToken: String?) {
        val body = JSONObject()
        if (deviceToken != null) body.put("device_token", deviceToken)
        request("DELETE", "/session", body)
    }

    fun me(): String = request("GET", "/me").getJSONObject("messenger").getString("name")

    fun setOnDuty(onDuty: Boolean) {
        request("PATCH", "/status", JSONObject().put("on_duty", onDuty))
    }

    fun uploadLocation(latitude: Double, longitude: Double, accuracy: Float?, recordedAtIso: String) {
        val body = JSONObject()
            .put("latitude", latitude)
            .put("longitude", longitude)
            .put("recorded_at", recordedAtIso)
        if (accuracy != null) body.put("accuracy", accuracy.toDouble())
        request("POST", "/location", body)
    }

    fun registerDevice(pushToken: String, appVersion: String) {
        request(
            "POST", "/devices",
            JSONObject().put("token", pushToken).put("platform", "android").put("app_version", appVersion)
        )
    }

    fun tasks(): TaskLists {
        val json = request("GET", "/tasks")
        return TaskLists(parseTasks(json.optJSONArray("assigned")), parseTasks(json.optJSONArray("waiting")))
    }

    private fun parseTasks(array: JSONArray?): List<TaskItem> {
        if (array == null) return emptyList()
        return (0 until array.length()).map { index ->
            val task = array.getJSONObject(index)
            TaskItem(
                barcode = task.optString("barcode"),
                status = task.optString("status"),
                target = task.optString("target").takeIf { it.isNotBlank() && it != "null" },
                deliveryTime = task.optString("delivery_time").takeIf { it.isNotBlank() && it != "null" }
            )
        }
    }

    private fun request(method: String, path: String, body: JSONObject? = null, authenticated: Boolean = true): JSONObject {
        val connection = URL("$base/api/v1/messenger$path").openConnection() as HttpURLConnection
        try {
            connection.requestMethod = method
            connection.connectTimeout = 15_000
            connection.readTimeout = 20_000
            connection.setRequestProperty("Accept", "application/json")
            if (authenticated) {
                val bearer = token ?: throw ApiException(401, "Not signed in")
                connection.setRequestProperty("Authorization", "Bearer $bearer")
            }
            if (body != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }

            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()

            if (status !in 200..299) {
                val message = runCatching { JSONObject(text).getJSONArray("errors").join(". ").replace("\"", "") }
                    .getOrNull() ?: "Server error ($status)"
                throw ApiException(status, message)
            }
            return if (text.isBlank()) JSONObject() else JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }
}
