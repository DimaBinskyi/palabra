import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_tts/flutter_tts.dart';

import '../../diagnostics/error_log.dart';

/// On-device Spanish speech, and the gate that hides it when there is none.
///
/// Two rules govern every use of this class.
///
/// **It is never part of the graded loop.** Tap-to-hear on a word card, the
/// post-answer feedback panel and the opt-in listening exercise are the only
/// callers. The default review mix never auto-plays audio: some Android TTS
/// engines fetch voice data the first time a voice is used, and an app whose
/// headline claim is that it makes no network calls must not put that on a path
/// the user did not choose. (The claim itself stays true — Palabra makes no
/// network calls; the system speech service is a separate app the user asked us
/// to talk to.)
///
/// **Every affordance is behind [isAvailable].** A phone with no Spanish voice
/// installed must show no speaker button at all, rather than a button that does
/// nothing. One unguarded [speak] is all it takes to break both rules at once,
/// which is why [speak] re-checks the gate itself instead of trusting callers.
class TtsService {
  TtsService({
    TtsEngine? engine,
    bool? androidProbe,
    this.probeTimeout = const Duration(seconds: 3),
    double? speechRate,
  }) : _engine = engine ?? FlutterTtsEngine(),
       // `Platform.isAndroid` is read once, here, so tests can drive both
       // branches of the probe below without faking dart:io.
       _androidProbe = androidProbe ?? Platform.isAndroid,
       speechRate =
           speechRate ?? rateFor(android: androidProbe ?? Platform.isAndroid);

  /// Tags tried in order before falling back to whatever the engine lists.
  ///
  /// Peninsular first because the bundle is Peninsular Spanish (the frequency
  /// ranks come from *Nuevo español en marcha*), then the two Latin-American
  /// tags that ship most often on phones sold outside Spain.
  static const preferredLanguages = <String>['es-ES', 'es-MX', 'es-US'];

  /// Android voices carry this feature when the audio is synthesised remotely.
  static const _remoteVoiceFeature = 'networkTts';

  final TtsEngine _engine;

  /// True when the availability probe must use the Android-only call.
  ///
  /// Correction B9: `isLanguageInstalled` does not exist outside Android in
  /// flutter_tts 4.2.5 — on iOS it raises `MissingPluginException`, which this
  /// class converts to `false`, and TTS would then be permanently invisible on
  /// every iPhone. `isLanguageAvailable` is the iOS equivalent, and the two are
  /// not interchangeable on Android: there `isLanguageAvailable` answers "the
  /// engine knows this language", including languages whose voice data has not
  /// been downloaded and which therefore cannot speak offline.
  final bool _androidProbe;

  /// Budget for the WHOLE availability ladder, not per call.
  ///
  /// `getLanguages` can hang indefinitely on a misconfigured Android engine.
  /// Nothing may wait on this: the probe runs lazily on first use and answers
  /// `false` when the budget runs out, so a broken engine costs a hidden button
  /// rather than a frozen screen.
  final Duration probeTimeout;

  /// How fast the voice reads, on whichever scale this platform uses.
  ///
  /// Slower than the platform default, because a foreign word read at
  /// conversational speed cannot be imitated: a learner needs to hear the
  /// syllables, not the sentence. See [iosSpeechRate] and [androidSpeechRate] —
  /// the two numbers are not comparable, which is the whole reason both exist.
  final double speechRate;

  /// **The two scales are different, and mixing them up is silent.**
  ///
  /// flutter_tts 4.2.5 passes the value straight through to the platform, and
  /// the platforms disagree about what 1.0 means: on iOS the rate is
  /// `AVSpeechUtterance.rate`, where 0.5 is `AVSpeechUtteranceDefaultSpeechRate`
  /// and 1.0 is the fastest speech the synthesiser will produce; on Android it
  /// is `TextToSpeech.setSpeechRate`, where **1.0 is normal** and 0.5 is already
  /// half speed. One shared constant is therefore either barely slower than
  /// default (iOS) or a drawl (Android), depending on which platform it was
  /// tuned on.
  ///
  /// Both values below are "clearly slower than a native speaker, still one
  /// word rather than separate syllables": ~76% of default on iOS, 70% of
  /// normal on Android.
  static const iosSpeechRate = 0.38;
  static const androidSpeechRate = 0.7;

  /// The default [speechRate] for a platform. See [iosSpeechRate].
  static double rateFor({required bool android}) =>
      android ? androidSpeechRate : iosSpeechRate;

  Future<bool>? _probe;
  String? _language;
  bool _configured = false;

  /// Whether a Spanish voice exists on this device. Cached after the first ask.
  ///
  /// Safe to call from `build`: the future is created once and every later
  /// caller awaits the same one.
  Future<bool> get isAvailable => _probe ??= _resolveLanguage();

  /// The tag the probe settled on, or null before/without a usable voice.
  ///
  /// Settings shows it next to «Проверить голос»: "es-ES" is the difference
  /// between a user thinking the feature is broken and knowing which voice
  /// their phone picked.
  String? get language => _language;

  /// Speaks [text], or does nothing at all when no Spanish voice exists.
  ///
  /// Deliberately silent on failure rather than throwing. This is called from a
  /// tap handler on a screen whose job is something else; an exception here
  /// must not take down a word card, and a user who taps a speaker and hears
  /// nothing has already been told what happened.
  Future<void> speak(String text) async {
    final utterance = text.trim();
    if (utterance.isEmpty) return;
    if (!await isAvailable) return;

    try {
      await _configure();
      await _engine.speak(utterance);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'tts speak');
    }
  }

  /// Cuts off whatever is being said. Called when a card is dismissed.
  Future<void> stop() async {
    if (_probe == null) return;
    try {
      await _engine.stop();
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'tts stop');
    }
  }

  /// Runs the probe again. For the Settings screen, after the user has been
  /// sent to the system voice-download page and come back.
  void invalidate() {
    _probe = null;
    _language = null;
    _configured = false;
  }

  /// Finds a Spanish voice, or gives up inside [probeTimeout].
  Future<bool> _resolveLanguage() async {
    final ladder = _firstSupportedLanguage();
    // A hung engine's future can complete — or throw — long after the timeout
    // has already answered. Attaching a listener here keeps that late failure
    // from surfacing as an unhandled async error, which `ErrorLog` would then
    // file as a crash the user never saw.
    unawaited(ladder.catchError((Object _) => null));

    try {
      _language = await ladder.timeout(probeTimeout);
    } catch (error, stack) {
      // Everything: TimeoutException, PlatformException from a dead engine,
      // MissingPluginException on a platform without the plugin, and the type
      // errors a channel that answers with an unexpected shape produces. There
      // is no failure here worth propagating — the answer to all of them is
      // "no voice", and the button stays hidden.
      ErrorLog.installed?.record(error, stack, context: 'tts availability');
      _language = null;
    }
    return _language != null;
  }

  Future<String?> _firstSupportedLanguage() async {
    for (final tag in preferredLanguages) {
      if (await _supports(tag)) return tag;
    }

    // Last resort, and the reason the timeout wraps the whole ladder rather
    // than each step: engines in the wild report `es_AR`, `es-419` and plain
    // `es`, none of which are in the list above.
    final listed = await _engine.languages();
    if (listed is! List) return null;
    for (final entry in listed) {
      final tag = entry?.toString();
      if (tag == null || !_isSpanish(tag)) continue;
      if (await _supports(tag)) return tag;
    }
    return null;
  }

  Future<bool> _supports(String tag) async {
    final answer = _androidProbe
        ? await _engine.isLanguageInstalled(tag)
        : await _engine.isLanguageAvailable(tag);
    // Never `answer as bool`: a channel may answer with 0/1, a string, or null
    // on an engine that does not implement the call, and a cast would turn a
    // missing voice into a crash.
    return answer == true;
  }

  /// Whether [tag] names Spanish.
  ///
  /// The separator check is not pedantry: a bare `startsWith('es')` would also
  /// accept anything a future engine happens to prefix that way, and this
  /// decides whether the app speaks at all.
  static bool _isSpanish(String tag) {
    final code = tag.toLowerCase().replaceAll('_', '-');
    return code == 'es' || code.startsWith('es-');
  }

  /// Applies language, rate and voice once, on the first [speak].
  ///
  /// Not done inside the probe: `getVoices` is a second call that can hang on
  /// the same broken engines [probeTimeout] exists for, and the probe's answer
  /// is needed to decide whether to draw a button at all.
  Future<void> _configure() async {
    if (_configured) return;
    final tag = _language;
    if (tag == null) return;

    await _engine.setLanguage(tag);
    await _engine.setSpeechRate(speechRate);
    await _preferOfflineVoice(tag);
    // Last, so a failure above is retried on the next tap rather than leaving
    // the engine speaking Russian words with an English voice forever.
    _configured = true;
  }

  /// Picks a voice that synthesises on the device, where the platform says.
  ///
  /// Android exposes a `networkTts` feature flag on remote voices. Preferring a
  /// local one is the difference between a tap that works on a plane and a tap
  /// that silently does nothing — and it keeps a user-initiated action from
  /// reaching out when it does not have to.
  ///
  /// Entirely best-effort: `getVoices` is unimplemented on some platforms and
  /// returns shapes that vary by engine, so any failure just leaves the default
  /// voice in place, which still speaks.
  Future<void> _preferOfflineVoice(String tag) async {
    try {
      final voices = await _engine.voices().timeout(probeTimeout);
      if (voices is! List) return;

      for (final entry in voices) {
        if (entry is! Map) continue;
        final name = entry['name']?.toString();
        final locale = entry['locale']?.toString();
        if (name == null || locale == null) continue;
        if (!_sameLanguage(locale, tag)) continue;
        if (_isRemoteVoice(entry['features'])) continue;

        await _engine.setVoice({'name': name, 'locale': locale});
        return;
      }
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'tts voice selection');
    }
  }

  static bool _sameLanguage(String a, String b) =>
      a.toLowerCase().replaceAll('_', '-') ==
      b.toLowerCase().replaceAll('_', '-');

  /// Whether a voice's feature list marks it as synthesised off the device.
  ///
  /// The value arrives as a `List<String>` on some engines and a comma-joined
  /// `String` on others, so this reads the rendered form of whatever came back
  /// rather than assuming either.
  static bool _isRemoteVoice(Object? features) =>
      features != null && features.toString().contains(_remoteVoiceFeature);
}

/// The platform speech engine, behind a seam.
///
/// Exists so the availability ladder can be tested against an engine that
/// hangs, throws or lies — the three behaviours real Android TTS engines
/// actually exhibit and the three no integration test can produce on demand.
/// Every method mirrors `FlutterTts` and returns its raw `dynamic`: the whole
/// point of [TtsService] is that it never trusts the shape.
abstract class TtsEngine {
  Future<Object?> isLanguageAvailable(String language);

  /// Android only. Raises `MissingPluginException` everywhere else, which is
  /// why [TtsService] branches on the platform before calling it.
  Future<Object?> isLanguageInstalled(String language);

  Future<Object?> languages();

  Future<Object?> voices();

  Future<void> setLanguage(String language);

  Future<void> setVoice(Map<String, String> voice);

  Future<void> setSpeechRate(double rate);

  Future<void> speak(String text);

  Future<void> stop();
}

/// The real engine. The only implementation that ships in a build.
class FlutterTtsEngine implements TtsEngine {
  FlutterTtsEngine([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  @override
  Future<Object?> isLanguageAvailable(String language) =>
      _tts.isLanguageAvailable(language);

  @override
  Future<Object?> isLanguageInstalled(String language) =>
      _tts.isLanguageInstalled(language);

  @override
  Future<Object?> languages() => _tts.getLanguages;

  @override
  Future<Object?> voices() => _tts.getVoices;

  @override
  Future<void> setLanguage(String language) => _tts.setLanguage(language);

  @override
  Future<void> setVoice(Map<String, String> voice) => _tts.setVoice(voice);

  @override
  Future<void> setSpeechRate(double rate) => _tts.setSpeechRate(rate);

  @override
  Future<void> speak(String text) => _tts.speak(text);

  @override
  Future<void> stop() => _tts.stop();
}
