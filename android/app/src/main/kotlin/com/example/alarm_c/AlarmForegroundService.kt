package com.example.alarm_c

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Vibrator
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.time.LocalDateTime
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

data class AlarmData(
    val symbol: String = "BTC",
    val target: Double,
    val direction: String,
    val frequency: Int,
    val note: String,
    val soundType: String = "Alarm",
    var isTriggered: Boolean = false,
    var triggeredAt: String? = null,
    var previousPrice: Double = Double.NaN,
    var isPaused: Boolean = false
)

class AlarmForegroundService : Service() {
    companion object {
        const val ACTION_UPDATE = "ACTION_UPDATE"
        const val ACTION_STOP_SOUND = "ACTION_STOP_SOUND"
        const val CHANNEL_ID = "alarm_monitor_channel"
        const val FOREGROUND_ID = 101
        const val TRIGGER_ID = 102
    }

    private val alarms = mutableListOf<AlarmData>()
    private var mediaPlayer: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())
    private val pollRunnable = object : Runnable {
        override fun run() {
            if (alarms.isNotEmpty()) {
                checkPrices()
                handler.postDelayed(this, 10000L) // Poll every 10s
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onDestroy() {
        super.onDestroy()
        handler.removeCallbacks(pollRunnable)
        stopAlarmSound()
        android.util.Log.d("AlarmService", "Service destroyed, cleaned up resources")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            when (intent?.action) {
                ACTION_UPDATE -> {
                    val alarmsJson = intent.getStringExtra("alarmsJson")
                    alarmsJson?.let { updateAlarmsFromJson(it) }
                }
                ACTION_STOP_SOUND -> {
                    stopAlarmSound()
                }
            }
            val activeAlarms = alarms.filter { !it.isTriggered && !it.isPaused }
            if (activeAlarms.isNotEmpty()) {
                try {
                    startForeground(FOREGROUND_ID, buildNotification("Monitoring ${activeAlarms.size} alarms"))
                } catch (e: Exception) {
                    android.util.Log.e("AlarmService", "Failed to start foreground: ${e.message}")
                }
                if (!handler.hasCallbacks(pollRunnable)) {
                    fetchBaselinesAndStart()
                }
            } else {
                try {
                    // Always call startForeground first to satisfy startForegroundService requirement on Android 12+
                    startForeground(FOREGROUND_ID, buildNotification("Stopping alarm monitor"))
                } catch (e: Exception) {
                    android.util.Log.e("AlarmService", "Failed to start foreground for shutdown: ${e.message}")
                }
                try {
                    stopForeground(true)
                } catch (e: Exception) {
                    android.util.Log.e("AlarmService", "Failed to stop foreground: ${e.message}")
                }
                stopSelf()
            }
        } catch (e: Exception) {
            android.util.Log.e("AlarmService", "Error in onStartCommand: ${e.message}")
        }
        return START_STICKY
    }

    private fun updateAlarmsFromJson(alarmsJson: String) {
        alarms.clear()
        try {
            val jsonArray = org.json.JSONArray(alarmsJson)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val alarm = AlarmData(
                    symbol = obj.optString("symbol", "BTC"),
                    target = obj.optDouble("target", 0.0),
                    direction = obj.optString("direction", "Up"),
                    frequency = obj.optInt("frequency", 10),
                    note = obj.optString("note", ""),
                    soundType = obj.optString("soundType", "Alarm"),
                    isTriggered = obj.optBoolean("isTriggered", false),
                    triggeredAt = obj.optString("triggeredAt", null),
                    isPaused = obj.optBoolean("isPaused", false)
                )
                alarms.add(alarm)
            }
        } catch (_: Exception) {
        }
    }

    private fun saveAlarmsToPrefs() {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val jsonArray = org.json.JSONArray()
            for (alarm in alarms) {
                val obj = org.json.JSONObject().apply {
                    put("symbol", alarm.symbol)
                    put("target", alarm.target)
                    put("direction", alarm.direction)
                    put("frequency", alarm.frequency)
                    put("note", alarm.note)
                    put("soundType", alarm.soundType)
                    put("isTriggered", alarm.isTriggered)
                    put("triggeredAt", alarm.triggeredAt)
                    put("isPaused", alarm.isPaused)
                }
                jsonArray.put(obj)
            }
            prefs.edit().putString("flutter.alarms", jsonArray.toString()).apply()
        } catch (_: Exception) {
        }
    }

    private fun fetchBaselinesAndStart() {
        Thread {
            for (alarm in alarms) {
                if (alarm.isTriggered || alarm.isPaused) continue
                val baseline = fetchPrice(alarm.symbol)
                if (!baseline.isNaN()) {
                    alarm.previousPrice = baseline
                }
            }
            handler.post(pollRunnable)
        }.start()
    }

    private fun checkPrices() {
        Thread {
            val activeAlarms = synchronized(alarms) { alarms.toList() }
            for (alarm in activeAlarms) {
                if (alarm.isTriggered || alarm.isPaused) continue
                val currentPrice = fetchPrice(alarm.symbol)
                if (currentPrice.isNaN()) continue
                
                handler.post {
                    val matchedAlarm = alarms.find { it.symbol == alarm.symbol && it.target == alarm.target && !it.isTriggered && !it.isPaused }
                    if (matchedAlarm != null) {
                        if (matchesTrigger(matchedAlarm.previousPrice, currentPrice, matchedAlarm)) {
                            triggerAlarm(matchedAlarm, currentPrice)
                        } else {
                            matchedAlarm.previousPrice = currentPrice
                        }
                    }
                }
            }
            
            handler.post {
                if (alarms.none { !it.isTriggered && !it.isPaused }) {
                    try {
                        stopForeground(true)
                    } catch (_: Exception) {}
                    stopSelf()
                } else {
                    val activeCount = alarms.count { !it.isTriggered && !it.isPaused }
                    updateForegroundNotification("Monitoring $activeCount alarms")
                }
            }
        }.start()
    }

    private fun matchesTrigger(previous: Double, current: Double, alarm: AlarmData): Boolean {
        return if (alarm.direction == "Up") {
            previous < alarm.target && current >= alarm.target
        } else {
            previous > alarm.target && current <= alarm.target
        }
    }

    private fun triggerAlarm(alarm: AlarmData, price: Double) {
        alarm.isTriggered = true
        alarm.triggeredAt = java.time.LocalDateTime.now().toString()
        showTriggerNotification(alarm, price)
        playAlarmSound(alarm)
        // vibrateOnce()  // Commented out to fix build
        saveAlarmsToPrefs()
    }

    private fun playAlarmSound(alarm: AlarmData) {
        try {
            val ringtoneType = when (alarm.soundType) {
                "Notification" -> RingtoneManager.TYPE_NOTIFICATION
                "Ringtone" -> RingtoneManager.TYPE_RINGTONE
                else -> RingtoneManager.TYPE_ALARM
            }
            val alarmUri = RingtoneManager.getDefaultUri(ringtoneType)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            mediaPlayer = MediaPlayer().apply {
                setAudioStreamType(AudioManager.STREAM_ALARM)
                setDataSource(applicationContext, alarmUri)
                isLooping = true
                prepare()
                start()
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAlarmSound() {
        try {
            mediaPlayer?.stop()
            mediaPlayer?.reset()
            mediaPlayer?.release()
            mediaPlayer = null
        } catch (_: Exception) {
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
            android.util.Log.d("AlarmService", "fetchPrice($symbol) response: $response")
            JSONObject(response).optString("price", "0").toDoubleOrNull() ?: Double.NaN
        } catch (e: Exception) {
            android.util.Log.e("AlarmService", "Error fetching price for $symbol: ${e.message}", e)
            Double.NaN
        }
    }

    private fun buildNotification(text: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = Notification.Builder(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setChannelId(CHANNEL_ID)
        }
        return builder.setContentTitle("BTCUSDT Monitor")
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }

    private fun updateForegroundNotification(text: String) {
        val notification = buildNotification(text)
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(FOREGROUND_ID, notification)
    }

    private fun showTriggerNotification(alarm: AlarmData, price: Double) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val content = "${alarm.symbol} target ${alarm.direction} ${alarm.target} reached at $price. ${alarm.note}"
        val builder = Notification.Builder(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setChannelId(CHANNEL_ID)
        }
        val notification = builder.setContentTitle("${alarm.symbol} Alarm")
            .setContentText(content)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_HIGH)
            .build()
        manager.notify(TRIGGER_ID + alarms.indexOf(alarm), notification)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "BTCUSDT Monitor",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Binance price monitor foreground service"
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }
}
