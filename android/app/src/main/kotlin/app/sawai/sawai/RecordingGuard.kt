package app.sawai.sawai

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import com.pravera.flutter_foreground_task.models.ForegroundServiceAction
import com.pravera.flutter_foreground_task.models.ForegroundServiceStatus
import com.pravera.flutter_foreground_task.service.ForegroundServiceManager
import java.util.Locale

/**
 * Tells the driver when recording stopped and they didn't stop it: the phone
 * restarted, the app was updated, or Android closed the app and didn't bring
 * it back.
 *
 * SawAI can't just start again by itself. Android 14 and later refuse a
 * location service started from the background unless the app may use location
 * "all the time", which SawAI doesn't ask for. A tap opens the app, and an
 * open app may start it.
 *
 * These texts are in res/values and not in strings.dart: no Flutter code runs
 * when they are shown.
 */
object RecordingGuard {
    const val EXTRA_START = "app.sawai.sawai.START_RECORDING"
    const val ACTION_CHECK = "app.sawai.sawai.CHECK_RECORDING"
    const val ACTION_KEEP_OFF = "app.sawai.sawai.KEEP_RECORDING_OFF"

    private const val CHANNEL = "recording_problems"
    private const val NOTIFICATION_ID = 513
    private const val PREFS = "recording_guard"
    private const val TOLD_AT = "told_at"
    private const val TELL_AGAIN_MS = 24 * 60 * 60 * 1000L

    /** Off, though the driver turned it on and never turned it off. */
    fun stoppedByItself(context: Context): Boolean =
        !ForegroundServiceStatus.getData(context).isCorrectlyStopped() &&
            !ForegroundServiceManager().isRunningService()

    /** Recording runs: nothing to tell, but keep looking. */
    fun recordingStarted(context: Context) {
        notifications(context).cancel(NOTIFICATION_ID)
        prefs(context).edit().remove(TOLD_AT).apply()
        // Doesn't wake the phone: it runs the next time the phone is awake.
        alarms(context).setInexactRepeating(
            AlarmManager.ELAPSED_REALTIME,
            SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_HALF_HOUR,
            AlarmManager.INTERVAL_HALF_HOUR,
            broadcast(context, ACTION_CHECK),
        )
    }

    /** Every half hour. Tells the driver once, then once a day. */
    fun check(context: Context) {
        if (ForegroundServiceStatus.getData(context).isCorrectlyStopped()) {
            alarms(context).cancel(broadcast(context, ACTION_CHECK))
            return
        }
        val told = prefs(context).getLong(TOLD_AT, 0)
        if (System.currentTimeMillis() - told < TELL_AGAIN_MS) return
        tellIfStopped(context, R.string.recording_closed)
    }

    fun tellIfStopped(context: Context, why: Int) {
        if (!stoppedByItself(context)) return
        val text = localized(context)
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?.putExtra(EXTRA_START, true) ?: return
        val keepOff = Notification.Action.Builder(
            null,
            text.getString(R.string.recording_keep_off),
            broadcast(context, ACTION_KEEP_OFF),
        ).build()
        show(context, R.string.recording_stopped, why, activity(context, 1, open), keepOff)
        prefs(context).edit().putLong(TOLD_AT, System.currentTimeMillis()).apply()
    }

    /** The driver answered "Keep it off": the same as stopping it in the app. */
    fun keepOff(context: Context) {
        if (!stoppedByItself(context)) return
        ForegroundServiceStatus.setData(context, ForegroundServiceAction.API_STOP)
        alarms(context).cancel(broadcast(context, ACTION_CHECK))
        notifications(context).cancel(NOTIFICATION_ID)
    }

    /** Recording runs, but the phone's location is switched off, or back on. */
    fun locationOff(context: Context, off: Boolean) {
        if (!off) return notifications(context).cancel(NOTIFICATION_ID)
        val settings = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
        show(context, R.string.recording_paused, R.string.recording_location_off,
            activity(context, 2, settings), null)
    }

    private fun show(
        context: Context,
        title: Int,
        body: Int,
        tap: PendingIntent,
        action: Notification.Action?,
    ) {
        val text = localized(context)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications(context).createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    text.getString(R.string.recording_channel),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_sawai)
            .setContentTitle(text.getString(title))
            .setContentText(text.getString(body))
            .setStyle(Notification.BigTextStyle().bigText(text.getString(body)))
            .setContentIntent(tap)
            .setAutoCancel(false)
        if (action != null) builder.addAction(action)
        notifications(context).notify(NOTIFICATION_ID, builder.build())
    }

    /** In the language chosen in the app, or else the phone's. */
    private fun localized(context: Context): Context {
        val lang = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.com.pravera.flutter_foreground_task.prefs.lang", null)
            ?: return context
        val config = Configuration(context.resources.configuration)
        config.setLocale(Locale(lang))
        return context.createConfigurationContext(config)
    }

    private fun broadcast(context: Context, action: String): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, RecordingGuardReceiver::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun activity(context: Context, id: Int, intent: Intent): PendingIntent =
        PendingIntent.getActivity(
            context,
            id,
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun alarms(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
}

/** Wakes [RecordingGuard] after a restart, after an update, and every half hour. */
class RecordingGuardReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, "android.intent.action.QUICKBOOT_POWERON" ->
                RecordingGuard.tellIfStopped(context, R.string.recording_phone_restarted)
            Intent.ACTION_MY_PACKAGE_REPLACED ->
                RecordingGuard.tellIfStopped(context, R.string.recording_app_updated)
            RecordingGuard.ACTION_CHECK -> RecordingGuard.check(context)
            RecordingGuard.ACTION_KEEP_OFF -> RecordingGuard.keepOff(context)
        }
    }
}
