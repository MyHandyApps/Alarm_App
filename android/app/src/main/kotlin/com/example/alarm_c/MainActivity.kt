package com.example.alarm_c

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

class MainActivity: FlutterActivity() {
    private val channelName = "alarm_c/monitor"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "fetchPrice" -> {
                    val price = fetchPrice()
                    if (price.isNaN()) {
                        result.error("FETCH_ERROR", "Unable to fetch price", null)
                    } else {
                        result.success(price)
                    }
                }
                "updateAlarms" -> {
                    try {
                        val alarms = call.argument<List<Map<String, Any>>>("alarms") ?: emptyList()
                        val alarmsJson = org.json.JSONArray().apply {
                            alarms.forEach { put(org.json.JSONObject(it)) }
                        }.toString()
                        val intent = Intent(this, AlarmForegroundService::class.java).apply {
                            action = AlarmForegroundService.ACTION_UPDATE
                            putExtra("alarmsJson", alarmsJson)
                        }
                        try {
                            startForegroundService(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "Failed to start service: ${e.message}")
                            result.error("SERVICE_ERROR", "Unable to start service: ${e.message}", null)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "Error preparing alarms: ${e.message}")
                        result.error("PARSE_ERROR", "Error parsing alarms: ${e.message}", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun fetchPrice(): Double {
        return try {
            val url = URL("https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
            val conn = url.openConnection() as HttpURLConnection
            conn.requestMethod = "GET"
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.connect()
            val reader = BufferedReader(InputStreamReader(conn.inputStream))
            val response = StringBuilder().apply {
                reader.forEachLine { append(it) }
            }.toString()
            reader.close()
            conn.disconnect()
            JSONObject(response).optString("price", "0").toDoubleOrNull() ?: Double.NaN
        } catch (_: Exception) {
            Double.NaN
        }
    }
}

