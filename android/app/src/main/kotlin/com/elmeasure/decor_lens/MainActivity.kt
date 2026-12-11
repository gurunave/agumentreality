package com.elmeasure.decor_lens

import android.media.AudioAttributes
import android.media.SoundPool
import android.speech.tts.TextToSpeech
import android.util.Log
import com.google.ar.core.ArCoreApk
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val sounds = mutableMapOf<String, Int>()
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    /** Plays a short effect from assets/sounds, loading it on first use. */
    private fun playSound(name: String) {
        try {
            val pool = soundPool ?: SoundPool.Builder()
                .setMaxStreams(4)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_GAME)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                .build()
                .also { created ->
                    soundPool = created
                    // A sound asked for before it finished loading plays as soon as it has.
                    created.setOnLoadCompleteListener { p, id, status ->
                        if (status == 0) p.play(id, 1f, 1f, 1, 0, 1f)
                    }
                }
            val loaded = sounds[name]
            if (loaded != null) {
                pool.play(loaded, 1f, 1f, 1, 0, 1f)
                return
            }
            if (!name.matches(Regex("[a-z_]+"))) return
            val key = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/sounds/$name.wav")
            val file = File(cacheDir, "sound_$name.wav")
            assets.open(key).use { input -> file.outputStream().use { input.copyTo(it) } }
            sounds[name] = pool.load(file.path, 1)
        } catch (e: Exception) {
            Log.w("DecorLens", "sound $name failed", e)
        }
    }

    private fun speak(text: String, pitch: Float) {
        try {
            val engine = tts
            if (engine == null) {
                tts = TextToSpeech(applicationContext) { status ->
                    ttsReady = status == TextToSpeech.SUCCESS
                    if (ttsReady) speak(text, pitch)
                }
                return
            }
            if (!ttsReady) return
            engine.setPitch(pitch)
            engine.setSpeechRate(1.0f)
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "decor-lens")
        } catch (e: Exception) {
            Log.w("DecorLens", "speech failed", e)
        }
    }

    override fun onDestroy() {
        try {
            tts?.shutdown()
            soundPool?.release()
        } catch (e: Exception) {
            Log.w("DecorLens", "cleanup failed", e)
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // The 3D AR camera view.
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "decor_lens/ar_view",
            ArDecorViewFactory(messenger, lifecycle),
        )

        // Sound effects and spoken lines for tapped ornaments.
        MethodChannel(messenger, "decor_lens/sound").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    playSound(call.argument<String>("name") ?: "")
                    result.success(null)
                }
                "speak" -> {
                    speak(
                        call.argument<String>("text") ?: "",
                        (call.argument<Number>("pitch") ?: 1.0).toFloat(),
                    )
                    result.success(null)
                }
                "stop" -> {
                    try {
                        tts?.stop()
                    } catch (e: Exception) {
                        Log.w("DecorLens", "stop failed", e)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Lets the app ask whether this phone can do 3D AR before opening it.
        MethodChannel(messenger, "decor_lens/arcore").setMethodCallHandler { call, result ->
            when (call.method) {
                "availability" ->
                    try {
                        result.success(ArCoreApk.getInstance().checkAvailability(this).name)
                    } catch (e: Exception) {
                        result.success("UNKNOWN_ERROR")
                    }
                "requestInstall" ->
                    try {
                        ArCoreApk.getInstance().requestInstall(this, true)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_FAILED", e.message, null)
                    }
                else -> result.notImplemented()
            }
        }
    }
}
