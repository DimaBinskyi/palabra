import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart' as zip;
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

import '../../domain/time/clock.dart';
import '../db/app_database.dart';
import '../dictionary/bundled_dictionary.dart';
import '../queries.dart';

/// The user's archive, as one file they can put somewhere safe.
///
/// Palabra has no server, no account and no sync, which means the copy on the
/// phone is the ONLY copy of the archive in existence. Platform backup covers
/// the ordinary cases; this covers the ones it does not — a user who turned
/// iCloud off, a move from iPhone to Android, a phone that went into the sea.
/// Without it, "a quiet archive of the words you live with" has a silent total
/// failure mode, and that makes export a defect to fix rather than a feature to
/// ship later.
///
/// It breaks no promise: a local file handed to the system share sheet. The
/// user picks iCloud Drive, Google Drive, Telegram-to-self or email; the OS does
/// the transfer; this app never opens a connection.
///
/// Two rules run through the whole class.
///
/// **The exported database is produced by `VACUUM INTO`, never by copying the
/// file.** A live drift database in WAL mode keeps recent writes in a `-wal`
/// sidecar, so a plain copy of `palabra.sqlite` is a database missing the last
/// session — silently, and only for the user who needed the backup.
///
/// **Import REPLACES; it never merges.** Two divergent copies of an FSRS
/// schedule cannot be reconciled without the sync machinery this product
/// deliberately does not have (vector clocks, tombstone reconciliation), and a
/// merge that guesses produces review histories that are wrong in ways nobody
/// can see. Client-side UUID primary keys mean a replace needs no id
/// reconciliation at all. The destruction is guarded twice: by a typed
/// confirmation in the UI, and by the automatic pre-import copy taken here.
class ArchiveService {
  ArchiveService({
    required AppDatabase database,
    required String databasePath,
    String? dictionaryPath,
    this.clock = const SystemClock(),
    this.sharer = const SystemShareSheet(),
    this.appVersion = currentAppVersion,
    this.bundleVersion = BundledDictionary.bundleVersion,
    Future<Directory> Function()? stagingDirectory,
    Future<Directory> Function()? safetyDirectory,
  }) : _db = database,
       _dbPath = databasePath,
       _bundlePath = dictionaryPath,
       _stagingDirectory = stagingDirectory ?? _defaultStagingDirectory,
       _safetyDirectory = safetyDirectory ?? defaultSafetyDirectory;

  /// The extension the archive is written with.
  ///
  /// Deliberately not `.zip`. It is a zip, and any tool will open it as one,
  /// but a distinct extension is what makes «Восстановить из файла» a one-tap
  /// decision instead of a hunt through a Downloads folder.
  static const archiveExtension = 'palabra';

  static const manifestEntry = 'manifest.json';
  static const databaseEntry = 'palabra.sqlite';

  /// Reserved for attachments. Empty today and written anyway — see [export].
  static const mediaEntry = 'media';

  /// Matches `version:` in `pubspec.yaml`, minus the build number.
  ///
  /// Hard-coded because `package_info_plus` is not a dependency and the pubspec
  /// is frozen; `archive_service_test.dart` reads the pubspec and fails if the
  /// two ever disagree, so this cannot quietly go stale.
  static const currentAppVersion = '1.0.0';

  /// How many pre-import copies to keep.
  ///
  /// More than one because the mistake this protects against — restoring the
  /// wrong file — is one a user can make twice in a row while trying to undo
  /// it. Not unbounded, because each one is a full copy of the database.
  static const safetyCopiesKept = 3;

  /// Directory the pre-import copies live in, under Documents.
  static const safetyDirectoryName = 'restore-backups';

  /// The prefix every pre-import copy's filename starts with.
  static const safetyCopyPrefix = 'palabra-before-restore-';

  /// Tables that have existed since schema v1.
  ///
  /// The check that an imported file is actually a Palabra database, and it
  /// deliberately does NOT use the current table list: an archive from an older
  /// version legitimately lacks tables added since, and rejecting it would make
  /// old backups — the ones most likely to be needed — unrestorable. Without
  /// some check, an empty or foreign `.sqlite` would be handed to drift, which
  /// would run `onCreate`, build an empty database and report success while
  /// having destroyed everything the user had.
  static const _requiredTables = <String>{
    'lemmas',
    'senses',
    'learning_units',
    'app_settings',
  };

  final AppDatabase _db;
  final String _dbPath;
  final String? _bundlePath;
  final Future<Directory> Function() _stagingDirectory;
  final Future<Directory> Function() _safetyDirectory;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  /// How the archive leaves the app. Injected so tests never open a share
  /// sheet, and so a future "save to Files" path is a second implementation
  /// rather than a branch in here.
  final ArchiveSharer sharer;

  final String appVersion;
  final int bundleVersion;

  /// Where drift keeps the live database.
  ///
  /// `AppDatabase` opens it with `driftDatabase(name: 'palabra')`, which resolves
  /// to `$applicationDocuments/palabra.sqlite`. The two must agree: this is the
  /// path that gets replaced on import, and `archive_service_test.dart` asserts
  /// that `app_database.dart` still names the database `palabra`.
  static Future<String> liveDatabasePath() async {
    final documents = await getApplicationDocumentsDirectory();
    return p.join(documents.path, 'palabra.sqlite');
  }

  /// `Documents/restore-backups/`, created on first use.
  ///
  /// Documents, not a cache or temp directory: the whole point of the
  /// pre-import copy is that it is still there tomorrow, when the user works
  /// out that they restored the wrong file. iOS purges `tmp` whenever it likes.
  static Future<Directory> defaultSafetyDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(p.join(documents.path, safetyDirectoryName))
        .create(recursive: true);
  }

  static Future<Directory> _defaultStagingDirectory() async => Directory(
    p.join((await getTemporaryDirectory()).path, 'palabra-archive'),
  );

  /// Writes a `.palabra` archive and hands it to the system share sheet.
  ///
  /// The archive holds three things: `manifest.json`, a freshly vacuumed
  /// `palabra.sqlite`, and an empty `media/`. The empty directory is not
  /// decoration — media capture is cut from MVP, and writing the entry now
  /// means a v2 archive with attachments has the same shape as a v1 one, so the
  /// importer that reads both never has to special-case its absence.
  Future<ArchiveExport> export() async {
    final scratch = await _scratch('export');
    final snapshot = File(p.join(scratch.path, databaseEntry));
    await _snapshotDatabase(snapshot);

    final manifest = ArchiveManifest(
      schemaVersion: _db.schemaVersion,
      bundleVersion: bundleVersion,
      appVersion: appVersion,
      exportedAt: clock.nowUtc().toIso8601String(),
      unitCount: await _liveUnitCount(),
      attribution: ArchiveAttribution.attribution,
      license: ArchiveAttribution.license,
    );

    final file = File(p.join(scratch.path, archiveName(clock.nowLocal())));
    await _zipArchive(
      // Pretty-printed: this file exists to be read by a human who has found a
      // `.palabra` on a hard drive years from now and wants to know what it is.
      manifestJson: const JsonEncoder.withIndent('  ')
          .convert(manifest.toJson()),
      databasePath: snapshot.path,
      targetPath: file.path,
    );
    // The loose copy would otherwise double the archive's footprint in a
    // directory nothing ever cleans but this method.
    await snapshot.delete();

    return ArchiveExport(
      file: file,
      manifest: manifest,
      shared: await sharer.share(file),
    );
  }

  /// Deflates the archive on a background isolate.
  ///
  /// `ZipEncoder` is pure Dart and entirely synchronous, and it is handed the
  /// whole database: on a full 2920-word import that is about 5 MB in and
  /// 1.7 MB out. Measured on an iPhone simulator, a tap on «Экспорт данных»
  /// took 5.4 seconds to reach the share sheet with the app painting nothing in
  /// between — the button greys out and the product looks dead, on the one
  /// screen whose whole job is to make the user trust it. `VACUUM INTO` was
  /// never the problem: drift already runs statements off this isolate.
  ///
  /// The closure crosses in a body that can see NOTHING else, for exactly the
  /// reason `LevelImportRunner._isolateBody` spells out: Dart closures share one
  /// context object per enclosing function, so a closure written inside
  /// [export] would capture that method's context — `this`, and through it the
  /// live `AppDatabase` and its broadcast streams — and `Isolate.run` would
  /// refuse it with «Illegal argument in isolate message: object is
  /// unsendable». Three strings is all that may cross.
  static Future<void> _zipArchive({
    required String manifestJson,
    required String databasePath,
    required String targetPath,
  }) {
    return Isolate.run(() async {
      final content = zip.Archive()
        ..add(zip.ArchiveFile.string(manifestEntry, manifestJson))
        ..add(
          zip.ArchiveFile.bytes(
            databaseEntry,
            await File(databasePath).readAsBytes(),
          ),
        )
        ..add(zip.ArchiveFile.directory(mediaEntry));

      await File(targetPath)
          .writeAsBytes(zip.ZipEncoder().encodeBytes(content), flush: true);
    });
  }

  /// Reads an archive's manifest without touching anything.
  ///
  /// The confirmation sheet needs it: «заменить» is a destructive word to type,
  /// and the user deserves to see what they are replacing their archive WITH —
  /// its date and its word count — before they type it.
  Future<ArchiveManifest> inspect(File archive) async =>
      _readManifest(await _readArchive(archive));

  /// Replaces the live database with the one inside [archive].
  ///
  /// Order is the whole design, and every step before the safety copy is
  /// non-destructive, so a bad archive fails with the user's data untouched:
  ///
  ///  1. decode the zip and parse the manifest;
  ///  2. refuse an archive from a newer schema than this build understands —
  ///     it would contain columns this version cannot read, and "migrating"
  ///     backwards means deleting the user's data by another name;
  ///  3. unpack the database into a staging file and check it really is one;
  ///  4. take the pre-import copy of the LIVE database — non-optional, because
  ///     the mistake this guards against (restoring last year's backup) is
  ///     otherwise unrecoverable and permanent;
  ///  5. close the live database, migrate the staged copy forward if it is
  ///     older, and swap it in.
  ///
  /// **The caller must rebuild everything, success or failure.** `close()` has
  /// been called on the `AppDatabase` this service was given the moment step 5
  /// begins, so every repository holding it is dead from then on — including
  /// when step 5 throws, which leaves the live FILE untouched and recoverable by
  /// a plain reboot of the service graph.
  Future<RestoreReport> import(File archive) async {
    final content = await _readArchive(archive);
    final manifest = _readManifest(content);

    if (manifest.schemaVersion > _db.schemaVersion) {
      throw ArchiveException(
        ArchiveProblem.fromNewerVersion,
        'archive is schema v${manifest.schemaVersion}, this build reads up to '
        'v${_db.schemaVersion} — update the app first',
      );
    }

    final entry = content.findFile(databaseEntry);
    if (entry == null) {
      throw const ArchiveException(
        ArchiveProblem.databaseMissing,
        'archive contains no $databaseEntry',
      );
    }

    final scratch = await _scratch('import');
    final staged = File(p.join(scratch.path, databaseEntry));
    await staged.writeAsBytes(entry.readBytes() ?? const <int>[], flush: true);

    // The file's own `user_version` decides, not the manifest: the manifest is
    // a document that can be edited, and drift will act on the pragma.
    final stagedVersion = _verifyDatabase(staged);
    if (stagedVersion > _db.schemaVersion) {
      throw ArchiveException(
        ArchiveProblem.fromNewerVersion,
        '$databaseEntry is schema v$stagedVersion, this build reads up to '
        'v${_db.schemaVersion} — update the app first',
      );
    }

    // Nothing above has written a byte the user could miss. Everything below
    // has, which is why the copy is taken exactly here.
    final safetyCopy = await _safetyCopy();

    await _db.close();

    final migratedFrom = stagedVersion < _db.schemaVersion
        ? stagedVersion
        : null;
    if (migratedFrom != null) await _migrateStaged(staged);

    await _replaceLiveDatabase(staged);
    scratch.deleteSync(recursive: true);

    return RestoreReport(
      manifest: manifest,
      safetyCopy: safetyCopy,
      migratedFrom: migratedFrom,
    );
  }

  /// Every pre-import copy still on disk, newest first.
  ///
  /// **This is the half that was missing, and without it the promise the backup
  /// screen makes — «Перед заменой сделана копия текущих данных» — was not
  /// true in the only sense that matters.** The copies live in the app's own
  /// `Documents/`, which iOS does not expose to the Files app unless
  /// `UIFileSharingEnabled` is set (it is not, and setting it would also put
  /// the live database and the diagnostics log in front of the user), so the
  /// document picker behind «Восстановить из файла» could never reach them —
  /// and a bare `.sqlite` is not a zip, so [import] would have refused it even
  /// if it could. The one destructive action in the product therefore
  /// advertised an undo that did not exist. This method, and
  /// [restoreFromDatabase] below, are that undo.
  ///
  /// A copy this service cannot open is skipped rather than listed: offering to
  /// restore a file that will fail at the point of no return is worse than not
  /// offering it at all.
  Future<List<SafetyCopy>> safetyCopies() async {
    final dir = await _safetyDirectory();
    if (!dir.existsSync()) return const [];

    final copies = <SafetyCopy>[];
    for (final file in dir.listSync().whereType<File>()) {
      final takenAt = safetyCopyTakenAt(p.basename(file.path));
      if (takenAt == null) continue;
      try {
        copies.add(
          SafetyCopy(
            file: file,
            takenAt: takenAt,
            unitCount: _databaseFacts(file).liveUnits,
          ),
        );
      } on ArchiveException {
        continue;
      }
    }

    copies.sort((a, b) => b.takenAt.compareTo(a.takenAt));
    return copies;
  }

  /// Replaces the live database with a bare `.sqlite` — a [SafetyCopy].
  ///
  /// Everything [import] does from step 3 onwards, minus the zip and the
  /// manifest: verify it is really a Palabra database, take a fresh pre-restore
  /// copy (so undoing an undo is possible too), close, migrate forward if it is
  /// older, swap. The source is copied into staging BEFORE that fresh copy is
  /// taken, which is what stops [_pruneSafetyCopies] from deleting the very
  /// file being restored when three copies already exist.
  ///
  /// **The caller must rebuild everything, success or failure** — see [import].
  Future<RestoreReport> restoreFromDatabase(File source) async {
    if (!source.existsSync()) {
      throw ArchiveException(
        ArchiveProblem.databaseMissing,
        'no file at ${source.path}',
      );
    }

    final scratch = await _scratch('restore');
    final staged = File(p.join(scratch.path, databaseEntry));
    await source.copy(staged.path);

    final facts = _databaseFacts(staged);
    if (facts.version > _db.schemaVersion) {
      throw ArchiveException(
        ArchiveProblem.fromNewerVersion,
        '${p.basename(source.path)} is schema v${facts.version}, this build '
        'reads up to v${_db.schemaVersion} — update the app first',
      );
    }

    final safetyCopy = await _safetyCopy();
    await _db.close();

    final migratedFrom = facts.version < _db.schemaVersion
        ? facts.version
        : null;
    if (migratedFrom != null) await _migrateStaged(staged);

    await _replaceLiveDatabase(staged);
    scratch.deleteSync(recursive: true);

    return RestoreReport(
      // Synthesised rather than null, so the restored-from summary reads the
      // same whichever of the two sources it came from. Every field is a fact
      // about the file that was just swapped in.
      manifest: ArchiveManifest(
        schemaVersion: facts.version,
        bundleVersion: bundleVersion,
        appVersion: appVersion,
        exportedAt:
            (safetyCopyTakenAt(p.basename(source.path)) ?? clock.nowLocal())
                .toUtc()
                .toIso8601String(),
        unitCount: facts.liveUnits,
        attribution: ArchiveAttribution.attribution,
        license: ArchiveAttribution.license,
      ),
      safetyCopy: safetyCopy,
      migratedFrom: migratedFrom,
    );
  }

  /// `palabra-before-restore-20260814-214748.sqlite` -> local `DateTime`.
  ///
  /// Null for any other name. The stamp is the ONLY record of when a copy was
  /// taken — mtime is touched by file managers, platform restores and iCloud —
  /// so a file whose name cannot be read is not a copy this service wrote.
  static DateTime? safetyCopyTakenAt(String fileName) {
    if (!fileName.startsWith(safetyCopyPrefix)) return null;
    final stamp = fileName.substring(safetyCopyPrefix.length).split('.').first;
    if (stamp.length != 15 || stamp[8] != '-') return null;

    int? part(int start, int end) => int.tryParse(stamp.substring(start, end));
    final year = part(0, 4);
    final month = part(4, 6);
    final day = part(6, 8);
    final hour = part(9, 11);
    final minute = part(11, 13);
    final second = part(13, 15);
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }
    return DateTime(year, month, day, hour, minute, second);
  }

  /// `palabra-archive-2026-08-13.palabra`.
  ///
  /// ISO order and ASCII digits regardless of locale: the name is sorted by a
  /// file manager and read by a human a year later, and a Russian month name
  /// would serve neither.
  static String archiveName(DateTime day) {
    String pad(int value, int width) => value.toString().padLeft(width, '0');
    final date = '${pad(day.year, 4)}-${pad(day.month, 2)}-${pad(day.day, 2)}';
    return 'palabra-archive-$date.$archiveExtension';
  }

  /// Writes a consistent, compacted copy of the live database to [target].
  ///
  /// `VACUUM INTO` rather than `File.copy` — see the note on the class. The
  /// checkpoint first is belt and braces: `VACUUM INTO` reads THROUGH the
  /// connection and already sees everything in the WAL, but truncating the log
  /// also leaves the main file on disk current, which is what the platform
  /// backup picks up.
  Future<void> _snapshotDatabase(File target) async {
    if (target.existsSync()) target.deleteSync();
    await _db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
    await _db.customStatement('VACUUM INTO ?', [target.path]);
  }

  Future<int> _liveUnitCount() async {
    final units = _db.learningUnits;
    final total = units.id.count();
    final query = _db.selectOnly(units)
      ..addColumns([total])
      ..where(alive(units));
    return (await query.getSingle()).read(total) ?? 0;
  }

  /// A clean, empty working directory named [name] under the staging root.
  Future<Directory> _scratch(String name) async {
    final root = await _stagingDirectory();
    final dir = Directory(p.join(root.path, name));
    // Wiped rather than reused: a previous run that died halfway leaves a
    // half-written `palabra.sqlite` behind, and reading that back as an archive
    // is the one bug in this file that could destroy an archive.
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    return dir.create(recursive: true);
  }

  Future<zip.Archive> _readArchive(File archive) async {
    if (!archive.existsSync()) {
      throw ArchiveException(
        ArchiveProblem.unreadableArchive,
        'no file at ${archive.path}',
      );
    }
    final bytes = await archive.readAsBytes();

    // The decoder walks a zip's central directory backwards from the end of the
    // file and answers with an EMPTY archive when it finds no record there, so
    // arbitrary bytes would otherwise be reported as "this backup has no
    // manifest" — which reads as a corrupt backup rather than the wrong file.
    // `PK` is the signature every zip member and end record starts with.
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw ArchiveException(
        ArchiveProblem.unreadableArchive,
        '${p.basename(archive.path)} is not a .$archiveExtension archive',
      );
    }

    try {
      return zip.ZipDecoder().decodeBytes(bytes);
    } on FormatException catch (error) {
      // `zip.ArchiveException` extends FormatException, so this covers both a
      // truncated zip and a file that was never one — the two things a document
      // picker will hand back when the user taps the wrong row.
      throw ArchiveException(
        ArchiveProblem.unreadableArchive,
        'not a readable .$archiveExtension archive: ${error.message}',
      );
    } catch (error) {
      // The decoder reads offsets out of the file it is parsing, so arbitrary
      // bytes can also surface as a RangeError before any format check runs.
      // Every one of them means the same thing to the user.
      throw ArchiveException(
        ArchiveProblem.unreadableArchive,
        'not a readable .$archiveExtension archive: $error',
      );
    }
  }

  ArchiveManifest _readManifest(zip.Archive content) {
    final entry = content.findFile(manifestEntry);
    if (entry == null) {
      throw const ArchiveException(
        ArchiveProblem.manifestMissing,
        'archive contains no $manifestEntry',
      );
    }

    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(entry.readBytes() ?? const <int>[]));
    } on FormatException catch (error) {
      throw ArchiveException(
        ArchiveProblem.manifestMalformed,
        '$manifestEntry is not valid JSON: ${error.message}',
      );
    }

    if (decoded is! Map<String, Object?>) {
      throw const ArchiveException(
        ArchiveProblem.manifestMalformed,
        '$manifestEntry is not a JSON object',
      );
    }
    return ArchiveManifest.fromJson(decoded);
  }

  /// Confirms [file] is a Palabra database and returns its schema version.
  int _verifyDatabase(File file) => _databaseFacts(file).version;

  /// Confirms [file] is a Palabra database and reads what the UI has to state
  /// about it before the user agrees to become it.
  ///
  /// The count is read here, off the FILE, rather than taken from a manifest: a
  /// pre-import copy has no manifest, and a manifest is a text document anybody
  /// can edit while the rows are the thing actually being restored.
  ({int version, int liveUnits}) _databaseFacts(File file) {
    sql.Database? db;
    try {
      db = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
      final tables = {
        for (final row in db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row['name'] as String,
      };

      final missing = _requiredTables.difference(tables);
      if (missing.isNotEmpty) {
        throw ArchiveException(
          ArchiveProblem.databaseUnreadable,
          '$databaseEntry is not a Palabra database: no '
          '${missing.join(", ")} table',
        );
      }

      final units = db.select(
        'SELECT COUNT(*) AS n FROM learning_units WHERE deleted_at IS NULL',
      );
      return (
        version: db.select('PRAGMA user_version').first['user_version'] as int,
        liveUnits: units.first['n'] as int,
      );
    } on sql.SqliteException catch (error) {
      throw ArchiveException(
        ArchiveProblem.databaseUnreadable,
        '$databaseEntry could not be opened: ${error.message}',
      );
    } finally {
      db?.close();
    }
  }

  /// Runs drift's own migration over the staged copy.
  ///
  /// Deliberately not a migration written here: `AppDatabase.migration` is the
  /// one tested path from an old schema to the current one, and a second
  /// implementation would be a second thing to keep correct forever. Opening
  /// the file and issuing one query is what triggers it — drift opens lazily.
  ///
  /// This constructs a second `AppDatabase`, which makes drift log its
  /// "created the database class multiple times" warning in debug builds. It
  /// does not apply: the live database has already been closed above and this
  /// one is a different file.
  Future<void> _migrateStaged(File staged) async {
    final db = AppDatabase(
      executor: NativeDatabase(staged),
      dictionaryPath: _bundlePath,
    );
    try {
      final row = await db.customSelect('PRAGMA user_version').getSingle();
      final version = row.read<int>('user_version');
      if (version != db.schemaVersion) {
        throw ArchiveException(
          ArchiveProblem.migrationFailed,
          'migration left $databaseEntry at v$version, expected '
          'v${db.schemaVersion}',
        );
      }
    } on ArchiveException {
      rethrow;
    } catch (error) {
      throw ArchiveException(
        ArchiveProblem.migrationFailed,
        'could not migrate $databaseEntry forward: $error',
      );
    } finally {
      // A close that fails must not replace the real error above.
      await db.close().catchError((Object _) {});
    }
  }

  /// Puts [staged] in the live database's place.
  ///
  /// Copied next to the live file and renamed, rather than copied over it:
  /// staging is a temp directory that may be on another volume (so `rename`
  /// from there can fail with EXDEV), and a copy that dies halfway would leave
  /// a truncated database where the user's archive used to be. A rename within
  /// one directory replaces atomically.
  Future<void> _replaceLiveDatabase(File staged) async {
    final live = File(_dbPath);
    await live.parent.create(recursive: true);

    final incoming = File('${live.path}.incoming');
    if (incoming.existsSync()) await incoming.delete();
    await staged.copy(incoming.path);

    // The sidecars describe the database being replaced. Left behind, sqlite
    // would try to recover the outgoing database's log into the incoming one.
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('${live.path}$suffix');
      if (sidecar.existsSync()) await sidecar.delete();
    }

    await incoming.rename(live.path);
  }

  /// Copies the live database aside before it is replaced.
  Future<File> _safetyCopy() async {
    final dir = await _safetyDirectory();
    await dir.create(recursive: true);

    final at = clock.nowLocal();
    String pad(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${at.year}${pad(at.month)}${pad(at.day)}-'
        '${pad(at.hour)}${pad(at.minute)}${pad(at.second)}';

    final copy = File(p.join(dir.path, '$safetyCopyPrefix$stamp.sqlite'));
    await _snapshotDatabase(copy);
    _pruneSafetyCopies(dir);
    return copy;
  }

  /// Keeps the [safetyCopiesKept] newest copies and deletes the rest.
  ///
  /// Sorted by name, which is sorted by time because the stamp is
  /// `YYYYMMDD-HHMMSS`. Mtime would be the obvious key and is the wrong one:
  /// restoring a backup rewrites nothing here, but a file manager, a platform
  /// restore or an iCloud sync can all touch mtime.
  void _pruneSafetyCopies(Directory dir) {
    final copies =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => p.basename(f.path).startsWith(safetyCopyPrefix))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));

    for (final stale in copies.skip(safetyCopiesKept)) {
      stale.deleteSync();
    }
  }
}

/// What an archive says about itself.
///
/// Only [schemaVersion] is load-bearing — it decides whether the archive can be
/// read at all. The rest is description, and the reader is deliberately lenient
/// about it: refusing to restore somebody's only backup because a cosmetic
/// field is missing would be the wrong trade every time.
class ArchiveManifest {
  const ArchiveManifest({
    required this.schemaVersion,
    required this.bundleVersion,
    required this.appVersion,
    required this.exportedAt,
    required this.unitCount,
    required this.attribution,
    required this.license,
  });

  factory ArchiveManifest.fromJson(Map<String, Object?> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int) {
      throw const ArchiveException(
        ArchiveProblem.manifestMalformed,
        'manifest.json has no integer schemaVersion',
      );
    }

    String text(String key) => json[key]?.toString() ?? '';
    return ArchiveManifest(
      schemaVersion: schemaVersion,
      bundleVersion: json['bundleVersion'] is int
          ? json['bundleVersion']! as int
          : 0,
      appVersion: text('appVersion'),
      exportedAt: text('exportedAt'),
      unitCount: json['unitCount'] is int ? json['unitCount']! as int : 0,
      attribution: text('attribution'),
      license: text('license'),
    );
  }

  /// Schema version of the database inside the archive.
  final int schemaVersion;

  /// Which build of the bundled dictionary the words were enriched from.
  final int bundleVersion;

  final String appVersion;

  /// ISO-8601, UTC. A string rather than a timestamp so the file reads the same
  /// in a text editor as it does in the app.
  final String exportedAt;

  /// Live learning units at export time. What «812 слов» in the restore
  /// confirmation is counting.
  final int unitCount;

  /// See [ArchiveAttribution]. Carried inside the archive because the archive
  /// is the one realistic way CC BY-SA material leaves this device.
  final String attribution;

  final String license;

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'bundleVersion': bundleVersion,
    'appVersion': appVersion,
    'exportedAt': exportedAt,
    'unitCount': unitCount,
    'attribution': attribution,
    'license': license,
  };
}

/// The credit and licence that travel with the data.
///
/// The bundled dictionary is derived from the Russian Wiktionary and is
/// therefore CC BY-SA — not a choice anyone made, a consequence. The attribution
/// screen states this inside the app, but an exported archive is the one path by
/// which that material realistically leaves the device (emailed to oneself, put
/// on a drive, handed to a new phone), so the same words go INSIDE the file.
///
/// Every string below is the exact text of the matching key in
/// `lib/src/l10n/app_ru.arb`, and `archive_service_test.dart` fails if they ever
/// drift apart. If that test fails, the attribution screen was reworded: copy
/// the new wording here rather than the other way round.
abstract final class ArchiveAttribution {
  /// `attributionCreator`
  static const creator =
      'Русский Викисловарь (ru.wiktionary.org) и его участники';

  /// `attributionExtraction`
  static const extraction = 'Извлечение: kaikki.org / Wiktextract';

  /// `attributionSourceUri`
  static const sourceUri = 'https://kaikki.org/dictionary/Russian/';

  /// `attributionModified`
  static const modified =
      'Данные изменены: значения отобраны и переформатированы, разметка '
      'удалена, добавлены частотность по учебникам A1-A2 (историческая '
      'колонка), частотность по субтитрам, уровни A1–C2 (оценены ИИ) и '
      'формы спряжения';

  /// `attributionLicenseName`
  static const licenseName = 'CC BY-SA 3.0/4.0';

  /// `attributionLicenseUri`
  static const licenseUri = 'https://creativecommons.org/licenses/by-sa/4.0/';

  /// `attributionRedistribution`
  static const redistribution =
      'Весь встроенный словарь распространяется под CC BY-SA 4.0.';

  /// `attributionNoExtraRestrictions`
  static const noExtraRestrictions =
      'Никаких дополнительных ограничений на эти данные не накладывается.';

  /// The four things CC BY-SA §3(a) requires be kept with the material:
  /// creator, source, an indication that it was changed, and how.
  static const attribution = '$creator\n$extraction\n$sourceUri\n$modified';

  /// The licence, its text, and the §2(a)(5)(B) no-further-restrictions notice.
  static const license =
      '$licenseName\n$licenseUri\n$redistribution\n$noExtraRestrictions';
}

/// The outcome of [ArchiveService.export].
class ArchiveExport {
  const ArchiveExport({
    required this.file,
    required this.manifest,
    required this.shared,
  });

  /// The written archive. It lives in a temp directory and is overwritten by
  /// the next export — the copy that matters is the one the share sheet made.
  final File file;

  final ArchiveManifest manifest;

  /// Whether the share sheet reported that the user chose a destination.
  ///
  /// Worth having, worth not over-trusting: Android only says whether an action
  /// was picked, not whether it finished, so this gates «Копия готова» and
  /// nothing more consequential.
  final bool shared;
}

/// One automatic pre-restore copy of the live database.
///
/// The archive the user exports is theirs to keep; THIS is the one the app
/// keeps for them, taken a moment before every replace without being asked. It
/// is a bare `.sqlite` rather than a `.palabra` on purpose — it never leaves the
/// device and never needs a manifest to describe it — which is exactly why it
/// has to be restorable from inside the app: no picker can see it and
/// [ArchiveService.import] would refuse it.
class SafetyCopy {
  const SafetyCopy({
    required this.file,
    required this.takenAt,
    required this.unitCount,
  });

  final File file;

  /// Local time, read from the filename stamp. See
  /// [ArchiveService.safetyCopyTakenAt].
  final DateTime takenAt;

  /// Live learning units inside it — what «812 слов» in the confirmation counts.
  final int unitCount;
}

/// The outcome of [ArchiveService.import].
class RestoreReport {
  const RestoreReport({
    required this.manifest,
    required this.safetyCopy,
    required this.migratedFrom,
  });

  /// What the restored archive said about itself.
  final ArchiveManifest manifest;

  /// The copy of the database as it was a moment before the replace.
  ///
  /// Surfaced to the user («Перед заменой сделана копия текущих данных»)
  /// because a destructive action the user cannot see an escape from is a
  /// destructive action they will not take.
  final File safetyCopy;

  /// Schema version the archive arrived at, or null when it needed no
  /// migration.
  final int? migratedFrom;
}

/// Why an archive could not be read or restored.
///
/// An enum rather than a message so the UI can say it in Russian: this class
/// is in the data layer and has no business holding user-facing copy.
enum ArchiveProblem {
  /// Not a zip, or not a file.
  unreadableArchive,

  manifestMissing,
  manifestMalformed,

  /// Written by a newer build than this one.
  fromNewerVersion,

  databaseMissing,

  /// Present, but not a Palabra database.
  databaseUnreadable,

  /// The archive was older and drift's migration did not complete.
  migrationFailed,
}

/// A named failure, with an English message for the error log.
class ArchiveException implements Exception {
  const ArchiveException(this.problem, this.message);

  final ArchiveProblem problem;
  final String message;

  @override
  String toString() => 'ArchiveException(${problem.name}): $message';
}

/// How a finished archive leaves the app.
abstract class ArchiveSharer {
  const ArchiveSharer();

  /// Returns whether the user picked a destination.
  Future<bool> share(File archive);
}

/// The system share sheet. The only implementation that ships in a build.
///
/// This is the entire transfer mechanism, and choosing it is what keeps the
/// zero-network promise: the user picks iCloud Drive, Drive, Telegram or mail,
/// and the OS — an app Palabra does not control and does not talk to — does the
/// upload.
class SystemShareSheet extends ArchiveSharer {
  const SystemShareSheet();

  @override
  Future<bool> share(File archive) async {
    final name = p.basename(archive.path);
    final result = await SharePlus.instance.share(
      ShareParams(
        // A zip is what it is, and declaring it is what makes Android offer
        // apps that can accept a file at all. `.palabra` alone resolves to no
        // MIME type and produces an empty chooser on some launchers.
        files: [XFile(archive.path, mimeType: 'application/zip')],
        fileNameOverrides: [name],
      ),
    );
    return result.status == ShareResultStatus.success;
  }

  // iPad popover anchoring (`sharePositionOrigin`) is deliberately not plumbed
  // through: share_plus centres the popover when no origin is given rather than
  // throwing, and threading a UI rectangle into the data layer to move it would
  // cost more than it buys on a product whose MVP targets phones.
}
