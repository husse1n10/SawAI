package app.sawai.sawai

import android.content.Intent
import android.os.Bundle
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Hosts the app, and reads text aloud for it ("sawai/voice"). Only voices
 * installed on the phone are used: a voice that needs the network would send
 * the text to the speech engine's server.
 *
 * Also passes on a tap on the "SawAI isn't recording" reminder ("sawai/recording"),
 * and on "Directions" on a suggestion's notification ("sawai/directions").
 */
class MainActivity : FlutterActivity() {
    private var tts: TextToSpeech? = null
    private var ready = false
    private var failed = false
    private val waiting = mutableListOf<() -> Unit>()
    private var startAsked = false
    private var directionsAsked = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) noteAsked(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteAsked(intent)
    }

    // Reopening the app from the recent apps list repeats the old intent, and
    // that isn't a tap on a notification.
    private fun noteAsked(intent: Intent) {
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        if (intent.getBooleanExtra(RecordingGuard.EXTRA_START, false)) startAsked = true
        if (intent.getBooleanExtra(Directions.EXTRA, false)) directionsAsked = true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PhoneUse.listen(flutterEngine.dartExecutor.binaryMessenger, this)
        // Other apps can open this one with the same extra. The way it opens is
        // always to the stop the driver added themselves.
        Directions.listen(flutterEngine.dartExecutor.binaryMessenger, this) {
            directionsAsked.also { directionsAsked = false }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sawai/voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> {
                        val text = call.argument<String>("text") ?: ""
                        val lang = call.argument<String>("lang") ?: "en"
                        whenReady { result.success(speak(text, lang)) }
                    }
                    "stop" -> {
                        tts?.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sawai/recording")
            .setMethodCallHandler { call, result ->
                if (call.method == "takeStart") {
                    // Other apps can open this one with the same extra. They can
                    // only resume a recording the driver had turned on.
                    val start = startAsked && RecordingGuard.stoppedByItself(this)
                    startAsked = false
                    result.success(start)
                } else {
                    result.notImplemented()
                }
            }
    }

    // The engine starts on first use, and answers on the main thread.
    private fun whenReady(action: () -> Unit) {
        if (ready) return action()
        waiting.add(action)
        if (tts != null) return
        tts = TextToSpeech(this) { status ->
            ready = true
            failed = status != TextToSpeech.SUCCESS
            waiting.forEach { it() }
            waiting.clear()
        }
    }

    /** "ok", or "noVoice" when there is no on-device voice for [lang]. */
    private fun speak(text: String, lang: String): String {
        val engine = tts
        if (engine == null || failed) return "noVoice"
        val want = if (lang == "ar") Locale("ar") else Locale.US
        val voice = try {
            engine.voices.orEmpty()
                .filter {
                    it.locale.language == want.language &&
                        !it.isNetworkConnectionRequired &&
                        TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features
                }
                .maxByOrNull { (if (it.locale.country == want.country) 1000 else 0) + it.quality }
        } catch (e: RuntimeException) {
            null
        } ?: return "noVoice"
        engine.voice = voice
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "sawai")
        return "ok"
    }

    override fun onDestroy() {
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }
}
