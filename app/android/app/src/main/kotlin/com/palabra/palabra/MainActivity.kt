package com.palabra.palabra

import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Host side of the answer-sound channel. Mirrored in `lib/src/platform/answer_sounds.dart`. */
private const val SOUND_CHANNEL = "palabra/sound"

/**
 * The one platform seam Android needs.
 *
 * Backup exclusion is declarative here (`backup_rules.xml` /
 * `data_extraction_rules.xml`), which is why only iOS has a channel for it. The
 * answer cues are not: Android has no "right"/"wrong" system sound either, so the
 * two WAV assets are loaded into a [SoundPool] — the API meant for exactly this,
 * short effects played repeatedly, with the decode paid once.
 *
 * `USAGE_ASSISTANCE_SONIFICATION` puts them on the same stream as UI feedback, so
 * they follow the user's system sound settings rather than the media volume they
 * may have set for something else entirely.
 */
class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null

    /** `AnswerSound` name -> SoundPool sample id. Two entries, forever. */
    private val samples = mutableMapOf<String, Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SOUND_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "play") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val name = call.arguments as? String
                if (name == null) {
                    result.error("bad-arguments", "play expects a sound name", null)
                    return@setMethodCallHandler
                }
                play(name, result)
            }
    }

    override fun onDestroy() {
        // Released with the activity rather than held for the process: a pool
        // keeping two decoded clips alive across a backgrounded app is memory
        // charged to a feature nobody is currently using.
        soundPool?.release()
        soundPool = null
        samples.clear()
        super.onDestroy()
    }

    private fun play(name: String, result: MethodChannel.Result) {
        try {
            val pool = soundPool ?: newPool().also { soundPool = it }
            val sample = samples[name] ?: load(pool, name).also { samples[name] = it }
            // `SoundPool.load` is asynchronous, so the very first play of each
            // clip can land before the decode finishes and simply be dropped.
            // That costs one silent cue per clip per launch; the alternative — an
            // OnLoadCompleteListener and a queue of pending plays — is real
            // machinery for the first answer of a session.
            pool.play(sample, 1f, 1f, 1, 0, 1f)
            result.success(null)
        } catch (error: Exception) {
            // Reported rather than swallowed: the symptom is silence, and silence
            // is indistinguishable from a phone on mute.
            result.error("unplayable-asset", "could not play $name: $error", null)
        }
    }

    private fun newPool(): SoundPool =
        SoundPool.Builder()
            // Two clips, and at most one at a time — a card is answered once.
            .setMaxStreams(1)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()

    /**
     * Loads `assets/sounds/<name>.wav` out of the Flutter asset bundle.
     *
     * Through `getLookupKeyForAsset`, never a hand-built path: Flutter decides
     * where assets land inside the APK, and that mapping is not ours to guess.
     */
    private fun load(pool: SoundPool, name: String): Int {
        val key = FlutterInjector.instance()
            .flutterLoader()
            .getLookupKeyForAsset("assets/sounds/$name.wav")
        assets.openFd(key).use { descriptor ->
            return pool.load(descriptor, 1)
        }
    }
}
