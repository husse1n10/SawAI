package app.sawai.sawai

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * A suggestion's notification ("sawai/suggestion"), apart from the recording one.
 *
 * It makes a sound and pops up, because there is little time to act on it. It
 * comes at most once a day for each stop, and only while parked. It is a
 * channel of its own, so the driver can silence it in Android's settings
 * without touching the rest.
 *
 * The texts come from strings.dart, except those Android needs by itself.
 */
object SuggestionNotice {
    private const val CHANNEL = "suggestions"
    private const val NOTIFICATION_ID = 514
    const val EXTRA_ID = "app.sawai.sawai.SUGGESTION"
    const val EXTRA_ANSWER = "app.sawai.sawai.ANSWER"

    /** To the recording service, while it runs. */
    var channel: MethodChannel? = null

    fun show(context: Context, call: MethodCall) {
        val id = call.argument<Int>("id") ?: return
        val forMs = (call.argument<Number>("forMs") ?: return).toLong()
        if (forMs <= 0) return
        val text = RecordingGuard.localized(context)
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        val body = call.argument<String>("text")
        val notification = builder(context, text)
            .setContentTitle(call.argument<String>("title"))
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            // Apart from the recording notification: Android would bundle the two,
            // cut the text short and hide the answers.
            .setGroup(CHANNEL)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(
                PendingIntent.getActivity(
                    context, 3, open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .setAutoCancel(true)
            .addAction(action(context, 4, id, "add", call.argument("add")))
            .addAction(action(context, 5, id, "straight", call.argument("straight")))
            // Names a place and a time: on a locked phone that hides sensitive
            // content, only this is shown.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                builder(context, text)
                    .setContentTitle(text.getString(R.string.suggestion_hidden))
                    .build(),
            )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) notification.setTimeoutAfter(forMs)
        notifications(context).notify(NOTIFICATION_ID, notification.build())
    }

    fun hide(context: Context) = notifications(context).cancel(NOTIFICATION_ID)

    private fun builder(context: Context, text: Context): Notification.Builder {
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications(context).createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    text.getString(R.string.suggestion_channel),
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        return b.setSmallIcon(R.drawable.ic_stat_sawai)
    }

    private fun action(context: Context, code: Int, id: Int, answer: String, label: String?) =
        Notification.Action.Builder(
            null,
            label,
            PendingIntent.getBroadcast(
                context,
                code,
                Intent(context, SuggestionAnswerReceiver::class.java)
                    .putExtra(EXTRA_ID, id)
                    .putExtra(EXTRA_ANSWER, answer),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        ).build()

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}

/** A tap on "Add stop" or "Go straight home": passed on to the recording service. */
class SuggestionAnswerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        SuggestionNotice.hide(context)
        SuggestionNotice.channel?.invokeMethod(
            "answer",
            mapOf(
                "id" to intent.getIntExtra(SuggestionNotice.EXTRA_ID, 0),
                "answer" to intent.getStringExtra(SuggestionNotice.EXTRA_ANSWER),
            ),
        )
    }
}
