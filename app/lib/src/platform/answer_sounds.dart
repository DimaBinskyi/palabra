import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import '../diagnostics/error_log.dart';

/// The two things an answer can sound like.
enum AnswerSound {
  /// A rising fourth, ~230ms. See `tools/sounds/generate.py`.
  correct,

  /// A falling minor third, ~290ms — "no", never "bad".
  wrong,
}

/// Injectable stand-in for the platform, so the decision to play a sound can be
/// tested without one. See [AnswerSounds.debugPlayer].
typedef SoundPlayer = Future<void> Function(AnswerSound sound);

/// A short sound after each answer: one for right, one for wrong.
///
/// **Why a method channel and two committed WAVs, rather than anything simpler.**
/// Flutter's own [SystemSound] cannot do this on the platform this app ships on:
/// on iOS `SystemSoundType.click` is the keyboard click, `.tick` is the picker
/// tick, and `.alert` is ignored on mobile outright — so the whole built-in
/// vocabulary is two near-identical clicks, and two clicks cannot mean "right"
/// and "wrong". An audio package would work, and would also be the first new
/// plugin in a dependency list every entry of which was argued for against the
/// no-network rule (see `pubspec.yaml`). This is ~40 lines of Swift and ~30 of
/// Kotlin against the `palabra/backup` channel's existing pattern, and it adds
/// nothing to the graph.
///
/// **It is not a reward.** The brief forbids the streak/XP/celebration class of
/// mechanic and this must not smuggle one in through the speaker: both sounds
/// are quiet, both are a couple of hundred milliseconds, and the wrong one falls
/// rather than buzzes. The sound design is in `tools/sounds/generate.py`, where
/// it can be argued with.
///
/// Failure is always silent, on the same reasoning as `TtsService.speak`: this
/// is called from the frame that shows a feedback panel, and a phone whose audio
/// session is busy must cost the user a sound rather than a card.
abstract final class AnswerSounds {
  /// Mirrored in `ios/Runner/AppDelegate.swift` and
  /// `android/app/src/main/kotlin/.../MainActivity.kt`.
  static const channel = MethodChannel('palabra/sound');

  /// Replaces the platform call. Tests only.
  ///
  /// The alternative is a mock method-channel handler, which cannot be reached
  /// at all: [play] short-circuits off-device (see below), so on a developer's
  /// Mac the channel is never invoked and there is nothing for a handler to
  /// observe. This seam is what lets a widget test assert that answering
  /// correctly asks for the correct sound.
  @visibleForTesting
  static SoundPlayer? debugPlayer;

  /// Plays [sound], or does nothing at all where there is nothing to play it.
  ///
  /// The platform gate is not an optimisation. Only the two mobile Runners host
  /// this channel, so on macOS — a dev target — every answer would otherwise
  /// raise `MissingPluginException` and, if that were recorded, fill the
  /// on-device error log with the news that a desktop has no handler.
  static Future<void> play(AnswerSound sound) async {
    final player = debugPlayer;
    if (player != null) return player(sound);
    if (!Platform.isIOS && !Platform.isAndroid) return;

    try {
      await channel.invokeMethod<void>('play', sound.name);
    } on PlatformException catch (error, stack) {
      // A real host-side failure — a missing asset, a refused audio session.
      // Worth recording, because the symptom is silence and silence is exactly
      // what a working "no voice installed" state looks like too.
      ErrorLog.installed?.record(error, stack, context: 'answer sound');
    } on MissingPluginException catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'answer sound');
    }
  }
}
