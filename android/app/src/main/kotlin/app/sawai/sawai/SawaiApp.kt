package app.sawai.sawai

import android.app.Application
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Gives the recording service its battery channel. It is set up here and not
 * in MainActivity because Android can restart the service after a reboot or a
 * kill without ever opening the app.
 */
class SawaiApp : Application() {
    override fun onCreate() {
        super.onCreate()
        FlutterForegroundTaskPlugin.addTaskLifecycleListener(BatteryChannel(this))
    }
}

/** "sawai/battery": the phone's battery level, and whether it's on a charger. */
private class BatteryChannel(private val context: Context) : FlutterForegroundTaskLifecycleListener {
    override fun onEngineCreate(flutterEngine: FlutterEngine?) {
        val messenger = flutterEngine?.dartExecutor?.binaryMessenger ?: return
        MethodChannel(messenger, "sawai/battery").setMethodCallHandler { call, result ->
            if (call.method == "read") result.success(read()) else result.notImplemented()
        }
    }

    /** Null if Android doesn't say. */
    private fun read(): Map<String, Any>? {
        // Android keeps the last one, so nothing is registered here.
        val now = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            ?: return null
        val level = now.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = now.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        if (level < 0 || scale <= 0) return null
        return mapOf(
            "percent" to level * 100 / scale,
            "plugged" to (now.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0),
        )
    }

    override fun onTaskStart(starter: FlutterForegroundTaskStarter) {}
    override fun onTaskRepeatEvent() {}
    override fun onTaskDestroy() {}
    override fun onEngineWillDestroy() {}
}
