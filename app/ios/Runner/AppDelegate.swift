import Flutter
import UIKit

/// Channel name, mirrored in `lib/src/platform/backup_exclusion.dart`.
private let backupChannelName = "palabra/backup"

/// Host side of the backup-exclusion channel.
///
/// Everything under Documents and Application Support goes into the user's
/// iCloud/iTunes backup by default. That default is exactly right for
/// `palabra.sqlite` — the only copy of the archive in existence — and exactly
/// wrong for the dictionary copy: 1.2MB regenerated from a shipped asset on the
/// next launch, charged to the user's iCloud quota forever.
///
/// iOS has no declarative equivalent of Android's `dataExtractionRules`; the
/// exclusion is a per-path resource flag. Hence these thirty lines instead of an
/// XML file.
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
