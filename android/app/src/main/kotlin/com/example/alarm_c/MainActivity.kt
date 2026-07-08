package com.example.alarm_c

import android.content.Context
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

    @Suppress("DEPRECATION")
    private fun isServiceRunning(serviceClass: Class<*>): Boolean {
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        for (service in manager.getRunningServices(Integer.MAX_VALUE)) {
            if (serviceClass.name == service.service.className) {
                return true
            }
        }
        return false
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "fetchPrice" -> {
                    val symbol = call.argument<String>("symbol") ?: "BTC"
                    Thread {
                        val price = fetchPrice(symbol)
                        runOnUiThread {
                            if (price.isNaN()) {
                                result.error("FETCH_ERROR", "Unable to fetch price for $symbol", null)
                            } else {
                                result.success(price)
                            }
                        }
                    }.start()
                }
                "updateAlarms" -> {
                    try {
                        val alarms = call.argument<List<Map<String, Any>>>("alarms") ?: emptyList()
                        val activeAlarms = alarms.filter {
                            val isTriggered = it["isTriggered"] as? Boolean ?: false
                            val isPaused = it["isPaused"] as? Boolean ?: false
                            !isTriggered && !isPaused
                        }
                        val alarmsJson = org.json.JSONArray().apply {
                            alarms.forEach { put(org.json.JSONObject(it)) }
                        }.toString()
                        val intent = Intent(this, AlarmForegroundService::class.java).apply {
                            action = AlarmForegroundService.ACTION_UPDATE
                            putExtra("alarmsJson", alarmsJson)
                        }
                        val isRunning = isServiceRunning(AlarmForegroundService::class.java)
                        if (activeAlarms.isNotEmpty() || isRunning) {
                            try {
                                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                                    startForegroundService(intent)
                                } else {
                                    startService(intent)
                                }
                                result.success(null)
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "Failed to start service: ${e.message}")
                                result.error("SERVICE_ERROR", "Unable to start service: ${e.message}", null)
                            }
                        } else {
                            result.success(null)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "Error preparing alarms: ${e.message}")
                        result.error("PARSE_ERROR", "Error parsing alarms: ${e.message}", null)
                    }
                }
                "stopAlarmSound" -> {
                    if (isServiceRunning(AlarmForegroundService::class.java)) {
                        val intent = Intent(this, AlarmForegroundService::class.java).apply {
                            action = AlarmForegroundService.ACTION_STOP_SOUND
                        }
                        try {
                            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "Failed to start service for stopAlarmSound: ${e.message}")
                        }
                    }
                    result.success(null)
                }
            }
        }
    }

    private fun fetchPrice(symbol: String): Double {
        return try {
            val pair = when (symbol.uppercase()) {
                "ETH" -> "ETHUSDT"
                else -> "BTCUSDT"
            }
            val url = URL("https://api.binance.com/api/v3/ticker/price?symbol=$pair")
            val conn = url.openConnection() as HttpURLConnection
            conn.requestMethod = "GET"
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            conn.connect()
            val reader = BufferedReader(InputStreamReader(conn.inputStream))
            val response = StringBuilder().apply {
                reader.forEachLine { append(it) }
            }.toString()
            reader.close()
            conn.disconnect()
            android.util.Log.d("MainActivity", "fetchPrice($symbol) response: $response")
            JSONObject(response).optString("price", "0").toDoubleOrNull() ?: Double.NaN
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Error fetching price for $symbol: ${e.message}", e)
            Double.NaN
        }
    }
}

