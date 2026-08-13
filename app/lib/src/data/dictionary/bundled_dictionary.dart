import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// Owns the lifecycle of the bundled, read-only `dictionary.sqlite`.
///
/// This file is the offline enrichment engine — 2920 es->ru lemmas built at dev
/// time by `tools/dictionary-pipeline`. It is never written to; captured words
/// are *copied* out of it into the user database (see `CaptureRepository`).
///
/// The asset has to be copied to a real file before SQLite can read it: Flutter
/// assets are packed inside the application package (inside the APK on Android)
/// and have no filesystem path.
class BundledDictionary {
  BundledDictionary._(this.db);

  final Database db;

  static const assetPath = 'assets/dictionary/dictionary.sqlite';
  static const seedAssetPath = 'assets/dictionary/seed_inbox.tsv';

  /// Bump when shipping a rebuilt bundle, to force the on-disk copy to refresh.
  ///
  /// The stamp also includes the asset's byte length, so an ordinary rebuild is
  /// picked up even if this is forgotten. Only a rebuild that lands on exactly
  /// the same size *and* the same version would be missed.
  static const bundleVersion = 1;

  /// Lazily built fold(text) -> text index, for accent-tolerant fallback.
  Map<String, String>? _foldedIndex;

  static Future<BundledDictionary> open() async {
    final bytes = await rootBundle.load(assetPath);
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'dictionary.sqlite'));
    final stamp = File(p.join(dir.path, 'dictionary.stamp'));
    final want = '$bundleVersion:${bytes.lengthInBytes}';

    if (!file.existsSync() ||
        !stamp.existsSync() ||
        stamp.readAsStringSync() != want) {
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
      await stamp.writeAsString(want);
    }

    return BundledDictionary._(sqlite3.open(file.path, mode: OpenMode.readOnly));
  }

  /// Opens a dictionary file directly, bypassing the asset copy.
  ///
  /// For tests and dev tooling, which can read `assets/dictionary/` off disk and
  /// have neither an asset bundle nor an application support directory.
  factory BundledDictionary.fromFile(String path) =>
      BundledDictionary._(sqlite3.open(path, mode: OpenMode.readOnly));

  /// Manifest rows: version, language pair, counts, source and licence.
  ///
  /// The licence entry is not decoration — the bundle is Wiktionary-derived and
  /// CC BY-SA, so the attribution screen reads it from here.
  Map<String, String> get meta => {
    for (final row in db.select('SELECT key, value FROM meta'))
      row['key'] as String: row['value'] as String,
  };

  /// The headword row for [text], or null. Matching is exact, then
  /// case-insensitive, then accent-folded.
  Row? findLemma(String text, {required String language}) {
    final q = text.trim();
    if (q.isEmpty) return null;

    final exact = db.select(
      'SELECT * FROM lemma WHERE text = ? AND language = ? LIMIT 1',
      [q, language],
    );
    if (exact.isNotEmpty) return exact.first;

    final lower = db.select(
      'SELECT * FROM lemma WHERE lower(text) = ? AND language = ? LIMIT 1',
      [q.toLowerCase(), language],
    );
    if (lower.isNotEmpty) return lower.first;

    // Fallback for input typed without accents ("esta" -> "está"). Only reached
    // after the exact forms miss, so it can never shadow a real headword.
    final folded = (_foldedIndex ??= _buildFoldedIndex())[foldAccents(q)];
    if (folded == null) return null;
    final byFold = db.select(
      'SELECT * FROM lemma WHERE text = ? AND language = ? LIMIT 1',
      [folded, language],
    );
    return byFold.isEmpty ? null : byFold.first;
  }

  /// The conjugation row whose inflected form is [form] — `hablo` -> `hablar`.
  ///
  /// Callers must try [findLemma] first: 114 forms in the bundle are also
  /// headwords in their own right (`habla` is both a verb form and a noun), and
  /// the headword reading is the one the user more likely meant.
  Row? findByForm(String form) {
    final q = form.trim().toLowerCase();
    if (q.isEmpty) return null;
    final rows = db.select(
      'SELECT * FROM conjugation WHERE lower(form) = ? LIMIT 1',
      [q],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Row? lemmaById(String id) {
    final rows = db.select('SELECT * FROM lemma WHERE id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : rows.first;
  }

  ResultSet sensesFor(String lemmaId) => db.select(
    'SELECT * FROM sense WHERE lemma_id = ? ORDER BY order_index',
    [lemmaId],
  );

  ResultSet conjugationsFor(String lemmaId) => db.select(
    'SELECT * FROM conjugation WHERE lemma_id = ? '
    "ORDER BY CASE number WHEN 'sg' THEN 0 ELSE 1 END, person",
    [lemmaId],
  );

  Map<String, String> _buildFoldedIndex() {
    final index = <String, String>{};
    for (final row in db.select('SELECT text FROM lemma')) {
      final text = row['text'] as String;
      // First writing wins, so the folded key stays stable across launches.
      index.putIfAbsent(foldAccents(text), () => text);
    }
    return index;
  }

  void dispose() => db.close();

  /// Lowercases and strips Spanish accents.
  ///
  /// `ñ` is deliberately preserved: folding it to `n` would merge genuinely
  /// different words (`año` / `ano`).
  static String foldAccents(String s) {
    // Lowercase-only: the input is already lowercased below.
    const from = 'áéíóúü';
    const to = 'aeiouu';
    final buffer = StringBuffer();
    for (final rune in s.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final i = from.indexOf(char);
      buffer.write(i == -1 ? char : to[i]);
    }
    return buffer.toString();
  }
}
