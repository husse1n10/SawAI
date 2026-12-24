package app.sawai.sawai

import android.Manifest
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * "sawai/usage": when the driver last opened Google Maps or Waze, which mostly
 * means that they are about to leave. Optional: the driver turns it on in
 * Privacy, and Android asks for its own permission.
 *
 * That permission covers every app, so everything else is skipped here, and only
 * that one time is passed on. Nothing is stored.
 */
object PhoneUse {
    private val maps = setOf("com.google.android.apps.maps", "com.waze")

    /** How far back the first look goes, to know which app is in front. */
    private const val FIRST_LOOK_MS = 6 * 60 * 60 * 1000L

    private var front: String? = null
    private var readTo = 0L
    private var opened: Long? = null

    fun listen(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, "sawai/usage").setMethodCallHandler { call, result ->
            when (call.method) {
                "allowed" -> result.success(allowed(context))
                "settings" -> result.success(openSettings(context))
                "lastMap" -> result.success(lastMap(context))
                else -> result.notImplemented()
            }
        }
    }

    private fun allowed(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java) ?: return false
        val mode = ops.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName,
        )
        // Not set in the settings yet: then Android goes by the permission itself.
        if (mode == AppOpsManager.MODE_DEFAULT) {
            return context.checkSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) ==
                PackageManager.PERMISSION_GRANTED
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    /** SawAI's own page if there is one, else the list of apps. */
    private fun openSettings(context: Context): Boolean {
        val list = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
        val own = Intent(list).setData(Uri.fromParts("package", context.packageName, null))
        for (intent in listOf(own, list)) {
            try {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
                // The page for one app isn't documented, so not every phone has it.
            }
        }
        return false
    }

    /** In milliseconds since 1970, or null if there was none lately. */
    private fun lastMap(context: Context): Long? {
        if (!allowed(context)) return null
        // Nobody opens an app with the screen off. Read next time.
        val power = context.getSystemService(PowerManager::class.java)
        if (power?.isInteractive != true) return opened
        val now = System.currentTimeMillis()
        if (readTo == 0L || readTo > now) readTo = now - FIRST_LOOK_MS
        val events = context.getSystemService(UsageStatsManager::class.java)
            ?.queryEvents(readTo, now) ?: return opened
        val e = UsageEvents.Event()
        while (events.getNextEvent(e)) {
            readTo = e.timeStamp + 1
            if (e.eventType != UsageEvents.Event.ACTIVITY_RESUMED) continue
            // Unlocking the phone with the map still open isn't opening it.
            if (e.packageName in maps && e.packageName != front) opened = e.timeStamp
            front = e.packageName
        }
        return opened
    }
}
