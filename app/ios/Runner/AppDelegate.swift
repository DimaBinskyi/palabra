import AudioToolbox
import Flutter
import UIKit

/// Channel name, mirrored in `lib/src/platform/backup_exclusion.dart`.
private let backupChannelName = "palabra/backup"

/// Channel name, mirrored in `lib/src/platform/answer_sounds.dart`.
private let soundChannelName = "palabra/sound"

/// Host side of the two channels this app needs a platform for.
///
/// **Backup exclusion.** Everything under Documents and Application Support goes
/// into the user's iCloud/iTunes backup by default. That default is exactly right
/// for `palabra.sqlite` — the only copy of the archive in existence — and exactly
/// wrong for the dictionary copy: 1.2MB regenerated from a shipped asset on the
/// next launch, charged to the user's iCloud quota forever. iOS has no
/// declarative equivalent of Android's `dataExtractionRules`; the exclusion is a
/// per-path resource flag. Hence these thirty lines instead of an XML file.
///
/// **Answer sounds.** iOS ships no "success"/"failure" system sound —
/// `SystemSoundType.click` is the keyboard click, `.alert` is ignored on mobile —
/// so the two cues are WAV assets played through `AudioServices`. See
/// `AnswerSounds` for why that beat adding an audio plugin.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: backupChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let paths = call.arguments as? [String] else {
        result(
          FlutterError(
            code: "bad-arguments",
            message: "excludeFromBackup expects a list of paths",
            details: nil))
        return
      }
      result(AppDelegate.excludeFromBackup(paths: paths))
    }

    let sound = FlutterMethodChannel(
      name: soundChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    sound.setMethodCallHandler { call, result in
      guard call.method == "play" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let name = call.arguments as? String else {
        result(
          FlutterError(
            code: "bad-arguments",
            message: "play expects a sound name",
            details: nil))
        return
      }
      AppDelegate.play(sound: name, result: result)
    }
  }

  /// Registered `SystemSoundID`s, by `AnswerSound` name.
  ///
  /// Cached because `AudioServicesCreateSystemSoundID` reads and parses the file,
  /// and this is called after every single answer. Two entries, forever.
  private static var soundIDs: [String: SystemSoundID] = [:]

  /// Plays one of the two answer cues.
  ///
  /// `AudioServicesPlaySystemSound` rather than `AVAudioPlayer`: it needs no
  /// audio session of its own, so it cannot interrupt — or be interrupted by —
  /// the system speech synthesiser the listening exercise uses, it never has to
  /// be retained to survive playback, and it honours the ringer switch, which is
  /// the behaviour a person reviewing vocabulary in a quiet carriage expects.
  ///
  /// A missing or unreadable asset is reported rather than swallowed: the symptom
  /// would be silence, and silence is indistinguishable from working correctly on
  /// a muted phone.
  private static func play(sound name: String, result: @escaping FlutterResult) {
    if let existing = soundIDs[name] {
      AudioServicesPlaySystemSound(existing)
      result(nil)
      return
    }

    // The asset key, not the path: Flutter renames assets into the bundle and
    // `lookupKey(forAsset:)` is the only supported way to find one.
    let key = FlutterDartProject.lookupKey(forAsset: "assets/sounds/\(name).wav")
    guard let path = Bundle.main.path(forResource: key, ofType: nil) else {
      result(
        FlutterError(
          code: "missing-asset",
          message: "no bundled sound named \(name)",
          details: key))
      return
    }

    var identifier: SystemSoundID = 0
    let status = AudioServicesCreateSystemSoundID(
      URL(fileURLWithPath: path) as CFURL, &identifier)
    guard status == kAudioServicesNoError else {
      result(
        FlutterError(
          code: "unplayable-asset",
          message: "could not register \(name): OSStatus \(status)",
          details: path))
      return
    }

    soundIDs[name] = identifier
    AudioServicesPlaySystemSound(identifier)
    result(nil)
  }

  /// Flags each existing path and returns the ones actually flagged.
  ///
  /// A missing path is not an error: the dictionary copy does not exist until
  /// the first launch has written it, and the Dart caller is allowed to run
  /// before that. Setting the flag on a *directory* covers its whole subtree
  /// including files created later, which is what makes that race harmless.
  private static func excludeFromBackup(paths: [String]) -> [String] {
    var applied: [String] = []
    for path in paths where FileManager.default.fileExists(atPath: path) {
      var url = URL(fileURLWithPath: path)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try url.setResourceValues(values)
        applied.append(path)
      } catch {
        // Non-fatal on purpose: failing to exclude a regenerable file wastes
        // quota, it does not lose data, and it must never stop the app booting.
        NSLog("palabra: could not exclude \(path) from backup: \(error)")
      }
    }
    return applied
  }
}
