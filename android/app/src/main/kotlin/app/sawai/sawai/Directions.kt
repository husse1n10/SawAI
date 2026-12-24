package app.sawai.sawai

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * "sawai/directions": opens the driver's own map app with the way to one stop.
 * Only when they tap it, and the app gets that location and nothing else: not
 * the stop's name, where they are, or where they are going after.
 */
object Directions {
    /** On the intent that opens SawAI from the notification's "Directions". */
    const val EXTRA = "app.sawai.sawai.DIRECTIONS"

    fun listen(messenger: BinaryMessenger, activity: Activity, take: () -> Boolean) {
        MethodChannel(messenger, "sawai/directions").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    result.success(
                        lat != null && lng != null && open(activity, lat, lng),
                    )
                }
                "take" -> result.success(take())
                else -> result.notImplemented()
            }
        }
    }

    private fun open(activity: Activity, lat: Double, lng: Double): Boolean {
        // Always with a point, also when the phone is in Arabic. About 1 m, as
        // the list in Privacy shows it.
        val at = String.format(Locale.ROOT, "%.5f,%.5f", lat, lng)
        val ways = listOf(
            // Starts guiding at once: Google Maps, and others that know it.
            "google.navigation:q=$at",
            // Any map app: a pin to start from.
            "geo:0,0?q=$at",
            "waze://?ll=$at&navigate=yes",
        )
        for (way in ways) {
            try {
                activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(way)))
                return true
            } catch (_: ActivityNotFoundException) {
                // The next one.
            }
        }
        return false
    }
}
