import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../diagnostics/error_log.dart';

/// Keeps regenerable files out of the user's iCloud backup.
///
/// Both of Palabra's directories are backed up by default, which is exactly
/// right for `palabra.sqlite` — with no server and no sync it is the only copy
/// of the archive that exists — and exactly wrong for the 1.2MB dictionary,
/// which is a copy of a shipped asset rewritten on the next launch. Left alone
/// it quietly consumes the user's iCloud quota forever, for a file that is
/// already in the app they downloaded.
///
/// Android does this declaratively in `backup_rules.xml` and
/// `data_extraction_rules.xml`; iOS has no such file, only a per-path resource
/// flag, hence the method channel.
///
/// **Invariant this relies on:** Application Support holds regenerable copies
/// only. Anything the user created belongs in Documents, next to the database.
abstract final class BackupExclusion {
  /// Mirrored in `ios/Runner/AppDelegate.swift`.
  static const channel = MethodChannel('palabra/backup');

  /// Flags the regenerable paths and returns the ones the platform accepted.
  ///
  /// Safe to call at any point in the boot sequence, including before the
  /// dictionary copy exists: the flag is set on the *directory*, and on iOS that
  /// covers the whole subtree, files written later included. The two file paths
  /// are named as well so the intent is legible next to the Android XML, and so
  /// a fresh install converges on the second launch even if the directory flag
  /// were ever to stop propagating.
  static Future<List<String>> excludeRegenerableFiles() async {
    // Android is declarative and every other platform is a dev target, so there
    // is nothing to call — and calling would raise MissingPluginException.
    if (!Platform.isIOS) return const [];

    final support = await getApplicationSupportDirectory();
    final diagnostics = await ErrorLog.diagnosticsDirectory();

    return exclude([
      support.path,
      p.join(support.path, 'dictionary.sqlite'),
      p.join(support.path, 'dictionary.stamp'),
      diagnostics.path,
    ]);
  }

  /// Sets `NSURLIsExcludedFromBackupKey` on each existing path in [paths].
  ///
  /// Missing paths are skipped by the host, not reported as failures.
  static Future<List<String>> exclude(List<String> paths) async {
    try {
      final applied = await channel.invokeListMethod<String>(
        'excludeFromBackup',
        paths,
      );
      return applied ?? const [];
    } on PlatformException catch (error, stack) {
      // Never fatal: the cost of failing here is wasted quota, not lost data,
      // and the boot sequence must not depend on it. It is recorded because a
      // silent regression would be invisible until a user complained about
      // iCloud, which is to say never.
      ErrorLog.installed?.record(error, stack, context: 'backup exclusion');
      return const [];
    } on MissingPluginException catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'backup exclusion');
      return const [];
    }
  }
}
