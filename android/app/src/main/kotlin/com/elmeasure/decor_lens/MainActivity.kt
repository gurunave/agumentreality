package com.elmeasure.decor_lens

import android.content.ContentValues
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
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
    private var music: MediaPlayer? = null
    private var musicOn = false

    /** Copies a bundled sound to a real file, which the players need. */
    private fun soundFile(name: String): File {
        val key = FlutterInjector.instance().flutterLoader()
            .getLookupKeyForAsset("assets/sounds/$name.wav")
        val file = File(cacheDir, "sound_$name.wav")
        assets.open(key).use { input -> file.outputStream().use { input.copyTo(it) } }
        return file
    }

    private fun setMusic(on: Boolean) {
        musicOn = on
        try {
            if (!on) {
                music?.pause()
                return
            }
            val player = music ?: MediaPlayer().also { created ->
                created.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                created.setDataSource(soundFile("music").path)
                created.isLooping = true
                created.setVolume(0.3f, 0.3f)
                created.prepare()
                music = created
            }
            if (!player.isPlaying) player.start()
        } catch (e: Exception) {
            Log.w("DecorLens", "music failed", e)
            music = null
        }
    }

    override fun onPause() {
        try {
            music?.pause()
            tts?.stop()
        } catch (e: Exception) {
            Log.w("DecorLens", "pause failed", e)
        }
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (musicOn) setMusic(true)
    }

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
            sounds[name] = pool.load(soundFile(name).path, 1)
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
            music?.release()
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
                "music" -> {
                    setMusic(call.argument<Boolean>("on") ?: false)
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

        // Saves a picture straight into the phone's gallery.
        MethodChannel(messenger, "decor_lens/gallery").setMethodCallHandler { call, result ->
            if (call.method != "savePng") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            if (bytes == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                // Older Android needs a storage permission; the app shares instead.
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, "christmas-2026-${System.currentTimeMillis()}.png")
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Decor Lens")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val uri = contentResolver.insert(collection, values)
                if (uri == null) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                contentResolver.openOutputStream(uri).use { it?.write(bytes) }
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                result.success(true)
            } catch (e: Exception) {
                Log.w("DecorLens", "gallery save failed", e)
                result.success(false)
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
