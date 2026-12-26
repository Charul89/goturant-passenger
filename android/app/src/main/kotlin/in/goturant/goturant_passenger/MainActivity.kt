package `in`.goturant.goturant_passenger

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.tts.TextToSpeech
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private val channelName = "in.goturant/native"
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var methodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        tts = TextToSpeech(this, this)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(inIntent: Intent?) {
        val acceptRideId = inIntent?.getStringExtra("accept_ride_id")
        if (!acceptRideId.isNullOrEmpty()) {
            val prefs = getSharedPreferences("goturant_bg_prefs", Context.MODE_PRIVATE)
            prefs.edit().putString("pending_accept_ride_id", acceptRideId).apply()
            methodChannel?.invokeMethod("onAcceptRide", acceptRideId)
        }
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            val res = tts?.setLanguage(Locale("hi", "IN"))
            ttsReady = res != TextToSpeech.LANG_MISSING_DATA && res != TextToSpeech.LANG_NOT_SUPPORTED
            if (!ttsReady) {
                tts?.setLanguage(Locale("en", "IN"))
                ttsReady = true
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel?.setMethodCallHandler { call, result ->
            val prefs = getSharedPreferences("goturant_bg_prefs", Context.MODE_PRIVATE)
            when (call.method) {
                "getApkCachePath" -> result.success(cacheDir.absolutePath)
                "canInstallPackages" -> {
                    val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        packageManager.canRequestPackageInstalls()
                    } else true
                    result.success(ok)
                }
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                        val settingsIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(settingsIntent)
                        result.success("permission_needed")
                    } else {
                        try {
                            val file = File(path)
                            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(installIntent)
                            result.success("started")
                        } catch (e: Exception) {
                            result.error("INSTALL_ERR", e.message, null)
                        }
                    }
                }
                "speakHindi" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (ttsReady && text.isNotEmpty()) {
                        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "gt_tts_${System.currentTimeMillis()}")
                    }
                    result.success(true)
                }
                "setAppInForeground" -> {
                    val isFg = call.argument<Boolean>("isForeground") ?: true
                    prefs.edit().putBoolean("is_foreground", isFg).apply()
                    if (isFg) {
                        GoTurantAlertService.dismissActiveAlerts(this)
                    }
                    result.success(true)
                }
                "hasOverlayPermission" -> {
                    val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        Settings.canDrawOverlays(this)
                    } else true
                    result.success(ok)
                }
                "requestOverlayPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
                        val i = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(i)
                    }
                    result.success(true)
                }
                "canUseFullScreenIntent" -> {
                    val ok = if (Build.VERSION.SDK_INT >= 34) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        nm.canUseFullScreenIntent()
                    } else true
                    result.success(ok)
                }
                "openFullScreenIntentSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= 34) {
                            val i = Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:$packageName")
                            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                            startActivity(i)
                        } else {
                            val i = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                            startActivity(i)
                        }
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "startBackgroundMonitor" -> {
                    prefs.edit()
                        .putString("supabase_url", call.argument<String>("supabaseUrl") ?: "")
                        .putString("supabase_anon", call.argument<String>("supabaseKey") ?: "")
                        .putString("role", call.argument<String>("role") ?: "passenger")
                        .putString("entity_id", call.argument<String>("entityId") ?: "")
                        .putString("profile_id", call.argument<String>("profileId") ?: "")
                        .putString("vehicle_category", call.argument<String>("vehicleCategory") ?: "")
                        .putFloat("captain_lat", (call.argument<Double>("lat") ?: 26.465).toFloat())
                        .putFloat("captain_lng", (call.argument<Double>("lng") ?: 79.515).toFloat())
                        .putFloat("max_radius_km", (call.argument<Double>("maxRadiusKm") ?: 6.0).toFloat())
                        .putBoolean("monitor_active", true)
                        .apply()

                    val svcIntent = Intent(this, GoTurantAlertService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(svcIntent)
                    } else {
                        startService(svcIntent)
                    }
                    result.success(true)
                }
                "stopBackgroundMonitor" -> {
                    prefs.edit().putBoolean("monitor_active", false).apply()
                    stopService(Intent(this, GoTurantAlertService::class.java))
                    result.success(true)
                }
                "consumePendingAcceptRideId" -> {
                    val id = prefs.getString("pending_accept_ride_id", "") ?: ""
                    if (id.isNotEmpty()) {
                        prefs.edit().remove("pending_accept_ride_id").apply()
                    }
                    result.success(id)
                }
                "showBigBroadcast" -> {
                    val title = call.argument<String>("title") ?: "GoTurant"
                    val body = call.argument<String>("body") ?: ""
                    GoTurantAlertService.showBroadcastNotification(this, title, body)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}
