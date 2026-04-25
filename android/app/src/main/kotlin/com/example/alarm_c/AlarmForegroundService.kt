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
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

data class AlarmData(
    val target: Double,
    val direction: String,
    val frequency: Int,
    val note: String,
    val soundType: String = "Alarm",
    var previousPrice: Double = Double.NaN
)

class AlarmForegroundService : Service() {
    companion object {
        const val ACTION_UPDATE = "ACTION_UPDATE"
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

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            when (intent?.action) {
                ACTION_UPDATE -> {
                    val alarmsJson = intent.getStringExtra("alarmsJson")
                    alarmsJson?.let { updateAlarmsFromJson(it) }
                }
            }
            if (alarms.isNotEmpty()) {
                try {
                    startForeground(FOREGROUND_ID, buildNotification("Monitoring ${alarms.size} alarms"))
                } catch (e: Exception) {
                    android.util.Log.e("AlarmService", "Failed to start foreground: ${e.message}")
                }
                if (!handler.hasCallbacks(pollRunnable)) {
                    fetchBaselinesAndStart()
                }
            } else {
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
                    target = obj.optDouble("target", 0.0),
                    direction = obj.optString("direction", "Up"),
                    frequency = obj.optInt("frequency", 10),
                    note = obj.optString("note", ""),
                    soundType = obj.optString("soundType", "Alarm")
                )
                alarms.add(alarm)
            }
        } catch (_: Exception) {
        }
    }

    private fun fetchBaselinesAndStart() {
        Thread {
            val baseline = fetchPrice()
            if (baseline.isNaN()) {
                return@Thread
            }
            for (alarm in alarms) {
                alarm.previousPrice = baseline
            }
            handler.post(pollRunnable)
        }.start()
    }

    private fun checkPrices() {
        val currentPrice = fetchPrice()
        if (currentPrice.isNaN()) return
        val toRemove = mutableListOf<AlarmData>()
        for (alarm in alarms) {
            if (matchesTrigger(alarm.previousPrice, currentPrice, alarm)) {
                triggerAlarm(alarm, currentPrice)
                toRemove.add(alarm)
            } else {
                alarm.previousPrice = currentPrice
            }
        }
        alarms.removeAll(toRemove)
        if (alarms.isEmpty()) {
            stopForeground(true)
            stopSelf()
        } else {
            updateForegroundNotification("Monitoring ${alarms.size} alarms")
        }
    }

    private fun matchesTrigger(previous: Double, current: Double, alarm: AlarmData): Boolean {
        return if (alarm.direction == "Up") {
            previous < alarm.target && current >= alarm.target
        } else {
            previous > alarm.target && current <= alarm.target
        }
    }

    private fun triggerAlarm(alarm: AlarmData, price: Double) {
        showTriggerNotification(alarm, price)
        playAlarmSound(alarm)
        vibrateOnce()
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

    private fun vibrateOnce() {
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createOneShot(600, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(600)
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

    private fun buildNotification(text: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("BTCUSDT Monitor")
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
        val content = "Target ${alarm.direction} ${alarm.target} reached at $price. ${alarm.note}"
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("BTCUSDT Alarm")
            .setContentText(content)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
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
