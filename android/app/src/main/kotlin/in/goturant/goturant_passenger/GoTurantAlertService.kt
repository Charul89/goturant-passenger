package `in`.goturant.goturant_passenger

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.concurrent.thread
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

class GoTurantAlertService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private var isRunning = false
    private var mediaPlayer: MediaPlayer? = null
    private var overlayView: View? = null

    private val pollTask = object : Runnable {
        override fun run() {
            if (!isRunning) return
            thread {
                try {
                    checkSupabaseUpdates()
                } catch (_: Exception) {
                }
            }
            handler.postDelayed(this, 4500L)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_ACCEPT_RIDE -> {
                val rideId = intent.getStringExtra("ride_id") ?: ""
                stopAlertAudioAndBanner()
                if (rideId.isNotEmpty()) {
                    handleAcceptAction(rideId)
                }
                return START_STICKY
            }
            ACTION_REJECT_RIDE -> {
                val rideId = intent.getStringExtra("ride_id") ?: ""
                stopAlertAudioAndBanner()
                if (rideId.isNotEmpty()) {
                    handleRejectAction(rideId)
                }
                return START_STICKY
            }
            ACTION_DISMISS_ALERT -> {
                stopAlertAudioAndBanner()
                return START_STICKY
            }
        }

        val monitorNotif = NotificationCompat.Builder(this, CHANNEL_MONITOR)
            .setContentTitle("GoTurant Active")
            .setContentText("Listening for real-time updates & broadcasts")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .setSilent(true)
            .build()

        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_MONITOR_ID, monitorNotif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIF_MONITOR_ID, monitorNotif)
        }

        if (!isRunning) {
            isRunning = true
            handler.post(pollTask)
        }
        return START_STICKY
    }

    private fun checkSupabaseUpdates() {
        val prefs = getSharedPreferences("goturant_bg_prefs", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("monitor_active", false)) return

        val urlBase = prefs.getString("supabase_url", "")?.trimEnd('/') ?: ""
        val anonKey = prefs.getString("supabase_anon", "") ?: ""
        if (urlBase.isEmpty() || anonKey.isEmpty()) return

        val role = prefs.getString("role", "passenger") ?: "passenger"
        val profileId = prefs.getString("profile_id", "") ?: ""
        val entityId = prefs.getString("entity_id", "") ?: ""
        val isForeground = prefs.getBoolean("is_foreground", false)

        // 1. Check broadcasts anytime (background or closed)
        val lastBcAt = prefs.getString("last_bc_at", "") ?: ""
        val bcQuery = StringBuilder("$urlBase/rest/v1/broadcast_notifications?order=created_at.desc&limit=3")
        if (lastBcAt.isNotEmpty()) {
            bcQuery.append("&created_at=gt.${URLEncoder.encode(lastBcAt, "UTF-8")}")
        }
        val bcArr = httpGetJsonArray(bcQuery.toString(), anonKey)
        if (bcArr != null && bcArr.length() > 0) {
            val newest = bcArr.getJSONObject(0)
            prefs.edit().putString("last_bc_at", newest.optString("created_at", "")).apply()
            val tRole = newest.optString("target_role", "all")
            val tPid = newest.optString("target_profile_id", "")
            val matches = tRole == "all" ||
                (role == "captain" && (tRole == "captain" || tRole == "on_duty_captains" || tRole == "inactive_captains")) ||
                (role == "passenger" && tRole == "passenger") ||
                (tRole == "single" && tPid == profileId)
            if (matches && !isForeground) {
                showBroadcastNotification(
                    this,
                    newest.optString("title", "GoTurant"),
                    newest.optString("body", "")
                )
            }
        }

        // 2. Background / closed ONLY compact incoming-call popups
        if (isForeground) return

        if (role == "passenger" && profileId.isNotEmpty()) {
            val rideUrl = "$urlBase/rest/v1/rides?passenger_id=eq.$profileId&status=in.(accepted,arriving,started)&order=created_at.desc&limit=1"
            val rArr = httpGetJsonArray(rideUrl, anonKey)
            if (rArr != null && rArr.length() > 0) {
                val r = rArr.getJSONObject(0)
                val rideKey = "${r.optString("id")}:${r.optString("status")}"
                if (prefs.getString("last_alert_key", "") != rideKey) {
                    prefs.edit().putString("last_alert_key", rideKey).apply()
                    val status = r.optString("status", "accepted").uppercase()
                    val otp = r.optString("otp", "")
                    val title = "GoTurant Ride $status • ₹${r.optInt("final_fare", 0)}"
                    val summary = "${r.optString("pickup_name")} → ${r.optString("drop_name")}\nOTP: $otp (${r.optDouble("distance_km", 0.0)} km)"
                    triggerCompactCallPopup(
                        rideId = r.optString("id"),
                        headerLine = title,
                        metricsLine = "${r.optDouble("distance_km", 0.0)} km • ₹${r.optInt("final_fare", 0)} • OTP $otp",
                        routeLine = "${r.optString("pickup_name")} → ${r.optString("drop_name")}",
                        isCaptain = false,
                        subText = summary
                    )
                }
            } else if (rArr != null && rArr.length() == 0) {
                prefs.edit().remove("last_alert_key").apply()
            }
        } else if (role == "captain" && entityId.isNotEmpty()) {
            val veh = prefs.getString("vehicle_category", "e_rickshaw") ?: "e_rickshaw"
            val rUrl = "$urlBase/rest/v1/rides?status=eq.searching&vehicle_category=eq.$veh&or=(offered_captain_id.eq.$entityId,offered_captain_id.is.null)&order=created_at.desc&limit=3"
            val rArr = httpGetJsonArray(rUrl, anonKey) ?: return
            val capLat = prefs.getFloat("captain_lat", 26.465f).toDouble()
            val capLng = prefs.getFloat("captain_lng", 79.515f).toDouble()
            val maxRad = prefs.getFloat("max_radius_km", 6.0f).toDouble()

            for (i in 0 until rArr.length()) {
                val r = rArr.getJSONObject(i)
                val rid = r.optString("id")
                val rejected = r.optJSONArray("rejected_captain_ids")?.toString() ?: "[]"
                if (rejected.contains(entityId)) continue
                val pLat = r.optDouble("pickup_lat", capLat)
                val pLng = r.optDouble("pickup_lng", capLng)
                val pickupKm = haversineKm(capLat, capLng, pLat, pLng)
                if (pickupKm > maxRad + 0.5) continue

                if (prefs.getString("last_alert_key", "") != rid) {
                    prefs.edit().putString("last_alert_key", rid).apply()
                    val isParcel = r.optString("booking_type", "ride") == "parcel"
                    val fare = r.optInt("final_fare", 0)
                    val tripKm = r.optDouble("distance_km", 0.0)
                    triggerCompactCallPopup(
                        rideId = rid,
                        headerLine = "${if (isParcel) "PARCEL" else "RIDE"} • ${r.optString("ride_code")} • ₹$fare",
                        metricsLine = "Pickup $pickupKm km • Trip $tripKm km • ₹$fare",
                        routeLine = "${r.optString("pickup_name")} → ${r.optString("drop_name")}",
                        isCaptain = true,
                        subText = "Pickup $pickupKm km • Trip $tripKm km • ₹$fare\n${r.optString("pickup_name")} → ${r.optString("drop_name")}"
                    )
                }
                break
            }
        }
    }

    private fun triggerCompactCallPopup(
        rideId: String,
        headerLine: String,
        metricsLine: String,
        routeLine: String,
        isCaptain: Boolean,
        subText: String
    ) {
        wakeScreenBriefly()
        playRideAlertWav()

        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val openPi = PendingIntent.getActivity(this, 10, openIntent, flags)

        val builder = NotificationCompat.Builder(this, CHANNEL_CALL)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(headerLine)
            .setContentText(metricsLine)
            .setStyle(NotificationCompat.BigTextStyle().bigText(subText))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setTimeoutAfter(15000L)
            .setContentIntent(openPi)
            .setFullScreenIntent(openPi, true)

        if (isCaptain) {
            val rejectIntent = Intent(this, GoTurantAlertService::class.java).apply {
                action = ACTION_REJECT_RIDE
                putExtra("ride_id", rideId)
            }
            val acceptIntent = Intent(this, GoTurantAlertService::class.java).apply {
                action = ACTION_ACCEPT_RIDE
                putExtra("ride_id", rideId)
            }
            val rejectPi = PendingIntent.getService(this, rideId.hashCode() + 1, rejectIntent, flags)
            val acceptPi = PendingIntent.getService(this, rideId.hashCode() + 2, acceptIntent, flags)
            builder.addAction(0, "Reject", rejectPi)
            builder.addAction(0, "Accept Ride", acceptPi)
        }

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_CALL_ID, builder.build())

        // If user enabled "Display over other apps", show exact compact incoming-call top banner too!
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)) {
            handler.post { showFloatingTopBanner(rideId, headerLine, metricsLine, routeLine, isCaptain) }
        }
    }

    private fun showFloatingTopBanner(
        rideId: String,
        headerLine: String,
        metricsLine: String,
        routeLine: String,
        isCaptain: Boolean
    ) {
        removeFloatingBanner()
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val dp = resources.displayMetrics.density

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val bg = GradientDrawable().apply {
                setColor(Color.parseColor("#18181B"))
                cornerRadius = 18f * dp
                setStroke((2f * dp).toInt(), Color.parseColor("#FFCA20"))
            }
            background = bg
            setPadding((14 * dp).toInt(), (12 * dp).toInt(), (14 * dp).toInt(), (12 * dp).toInt())
        }

        val titleTv = TextView(this).apply {
            text = headerLine
            setTextColor(Color.parseColor("#FFCA20"))
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
        }
        val metricsTv = TextView(this).apply {
            text = metricsLine
            setTextColor(Color.WHITE)
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
        }
        val routeTv = TextView(this).apply {
            text = routeLine
            setTextColor(Color.parseColor("#D4D4D8"))
            textSize = 12f
            maxLines = 2
        }
        card.addView(titleTv)
        card.addView(metricsTv)
        card.addView(routeTv)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, (10 * dp).toInt(), 0, 0)
        }

        if (isCaptain) {
            val rejectBtn = Button(this).apply {
                text = "Reject"
                setTextColor(Color.WHITE)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#DC2626"))
                    cornerRadius = 99f * dp
                }
                setOnClickListener {
                    stopAlertAudioAndBanner()
                    handleRejectAction(rideId)
                }
            }
            val acceptBtn = Button(this).apply {
                text = "Accept"
                setTextColor(Color.WHITE)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#16A34A"))
                    cornerRadius = 99f * dp
                }
                setOnClickListener {
                    stopAlertAudioAndBanner()
                    handleAcceptAction(rideId)
                }
            }
            val lp = LinearLayout.LayoutParams(0, (38 * dp).toInt(), 1f).apply {
                marginEnd = (6 * dp).toInt()
            }
            val lp2 = LinearLayout.LayoutParams(0, (38 * dp).toInt(), 1f).apply {
                marginStart = (6 * dp).toInt()
            }
            btnRow.addView(rejectBtn, lp)
            btnRow.addView(acceptBtn, lp2)
        } else {
            val dismissBtn = Button(this).apply {
                text = "Dismiss"
                setTextColor(Color.WHITE)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#3F3F46"))
                    cornerRadius = 99f * dp
                }
                setOnClickListener { stopAlertAudioAndBanner() }
            }
            val openBtn = Button(this).apply {
                text = "Open Ride"
                setTextColor(Color.BLACK)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#FFCA20"))
                    cornerRadius = 99f * dp
                }
                setOnClickListener {
                    stopAlertAudioAndBanner()
                    val i = Intent(this@GoTurantAlertService, MainActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    }
                    startActivity(i)
                }
            }
            val lp1 = LinearLayout.LayoutParams(0, (38 * dp).toInt(), 1f).apply {
                marginEnd = (6 * dp).toInt()
            }
            val lp2 = LinearLayout.LayoutParams(0, (38 * dp).toInt(), 1.3f).apply {
                marginStart = (6 * dp).toInt()
            }
            btnRow.addView(dismissBtn, lp1)
            btnRow.addView(openBtn, lp2)
        }
        card.addView(btnRow)

        val wrapper = LinearLayout(this).apply {
            setPadding((12 * dp).toInt(), (28 * dp).toInt(), (12 * dp).toInt(), 0)
            addView(card, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        }

        try {
            wm.addView(wrapper, params)
            overlayView = wrapper
            handler.postDelayed({ removeFloatingBanner() }, 23000L)
        } catch (_: Exception) {
            overlayView = null
        }
    }

    private fun handleAcceptAction(rideId: String) {
        val prefs = getSharedPreferences("goturant_bg_prefs", Context.MODE_PRIVATE)
        val urlBase = prefs.getString("supabase_url", "")?.trimEnd('/') ?: ""
        val anonKey = prefs.getString("supabase_anon", "") ?: ""
        val capId = prefs.getString("entity_id", "") ?: ""
        prefs.edit().putString("pending_accept_ride_id", rideId).apply()

        thread {
            if (urlBase.isNotEmpty() && anonKey.isNotEmpty() && capId.isNotEmpty()) {
                httpPostJson(
                    "$urlBase/rest/v1/rpc/accept_ride_atomic",
                    anonKey,
                    JSONObject().apply {
                        put("p_ride_id", rideId)
                        put("p_captain_id", capId)
                    }.toString()
                )
            }
        }
        val i = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("accept_ride_id", rideId)
        }
        startActivity(i)
    }

    private fun handleRejectAction(rideId: String) {
        val prefs = getSharedPreferences("goturant_bg_prefs", Context.MODE_PRIVATE)
        val urlBase = prefs.getString("supabase_url", "")?.trimEnd('/') ?: ""
        val anonKey = prefs.getString("supabase_anon", "") ?: ""
        val capId = prefs.getString("entity_id", "") ?: ""
        thread {
            if (urlBase.isNotEmpty() && anonKey.isNotEmpty() && capId.isNotEmpty()) {
                httpPostJson(
                    "$urlBase/rest/v1/rpc/dispatch_assign_next_captain",
                    anonKey,
                    JSONObject().apply {
                        put("p_ride_id", rideId)
                        put("p_reject_captain_id", capId)
                    }.toString()
                )
            }
        }
    }

    private fun wakeScreenBriefly() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            @Suppress("DEPRECATION")
            val wl = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "goturant:rideAlertWake"
            )
            wl.acquire(4500L)
        } catch (_: Exception) {
        }
    }

    private fun playRideAlertWav() {
        try {
            mediaPlayer?.release()
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            try {
                val afd = assets.openFd("flutter_assets/assets/sounds/ride_alert.wav")
                mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
            } catch (_: Exception) {
                mp.setDataSource(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))
            }
            mp.setOnCompletionListener { it.release() }
            mp.prepare()
            mp.start()
            mediaPlayer = mp
        } catch (_: Exception) {
        }
    }

    private fun removeFloatingBanner() {
        try {
            if (overlayView != null) {
                val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                wm.removeView(overlayView)
                overlayView = null
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAlertAudioAndBanner() {
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Exception) {
        }
        mediaPlayer = null
        handler.post { removeFloatingBanner() }
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIF_CALL_ID)
    }

    override fun onDestroy() {
        isRunning = false
        handler.removeCallbacksAndMessages(null)
        stopAlertAudioAndBanner()
        super.onDestroy()
    }

    private fun httpGetJsonArray(urlStr: String, anonKey: String): JSONArray? {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 5000
            readTimeout = 5000
            setRequestProperty("apikey", anonKey)
            setRequestProperty("Authorization", "Bearer $anonKey")
        }
        return try {
            if (conn.responseCode in 200..299) {
                val body = conn.inputStream.bufferedReader().readText()
                JSONArray(body)
            } else null
        } finally {
            conn.disconnect()
        }
    }

    private fun httpPostJson(urlStr: String, anonKey: String, jsonBody: String) {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 5000
            readTimeout = 5000
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("apikey", anonKey)
            setRequestProperty("Authorization", "Bearer $anonKey")
        }
        try {
            OutputStreamWriter(conn.outputStream).use { it.write(jsonBody) }
            conn.responseCode
        } catch (_: Exception) {
        } finally {
            conn.disconnect()
        }
    }

    private fun haversineKm(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
        val dLat = Math.toRadians(lat2 - lat1)
        val dLng = Math.toRadians(lng2 - lng1)
        val a = sin(dLat / 2).pow(2) + cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) * sin(dLng / 2).pow(2)
        val km = 6371.0 * 2.0 * asin(sqrt(a))
        return kotlin.math.round(km * 10.0) / 10.0
    }

    companion object {
        const val CHANNEL_MONITOR = "gt_monitor"
        const val CHANNEL_CALL = "gt_call_popup"
        const val CHANNEL_BROADCAST = "gt_broadcast"
        const val NOTIF_MONITOR_ID = 4101
        const val NOTIF_CALL_ID = 4102
        const val ACTION_ACCEPT_RIDE = "in.goturant.ACTION_ACCEPT_RIDE"
        const val ACTION_REJECT_RIDE = "in.goturant.ACTION_REJECT_RIDE"
        const val ACTION_DISMISS_ALERT = "in.goturant.ACTION_DISMISS_ALERT"

        fun createChannels(ctx: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL_MONITOR, "GoTurant Duty Monitor", NotificationManager.IMPORTANCE_LOW)
                )
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL_CALL, "GoTurant Ride Alerts", NotificationManager.IMPORTANCE_HIGH).apply {
                        setSound(null, null)
                        enableVibration(true)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    }
                )
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL_BROADCAST, "GoTurant Messages & Offers", NotificationManager.IMPORTANCE_HIGH)
                )
            }
        }

        fun dismissActiveAlerts(ctx: Context) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(NOTIF_CALL_ID)
            try {
                ctx.startService(Intent(ctx, GoTurantAlertService::class.java).apply { action = ACTION_DISMISS_ALERT })
            } catch (_: Exception) {
            }
        }

        fun showBroadcastNotification(ctx: Context, title: String, body: String) {
            createChannels(ctx)
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            } else PendingIntent.FLAG_UPDATE_CURRENT
            val pi = PendingIntent.getActivity(
                ctx,
                99,
                Intent(ctx, MainActivity::class.java).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP) },
                flags
            )
            val notif = NotificationCompat.Builder(ctx, CHANNEL_BROADCAST)
                .setSmallIcon(ctx.applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify((System.currentTimeMillis() % 100000).toInt() + 5000, notif)
        }
    }
}
