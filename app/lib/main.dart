import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'src/app.dart';
import 'src/data/dictionary/bundled_dictionary.dart';
import 'src/diagnostics/error_log.dart';
import 'src/platform/backup_exclusion.dart';

void main() {
  // Required before any asset is read (the bundled dictionary, the licence
  // texts below) or any platform channel is called.
  WidgetsFlutterBinding.ensureInitialized();

  // First, so that a failure in anything below is still recorded. There is no
  // crash reporting in this product; this file is the whole of it.
  ErrorLog().install();

  _registerBundledLicenses();

  // Fire-and-forget: this only spares the user's iCloud quota, and nothing on
  // screen waits for it.
  unawaited(BackupExclusion.excludeRegenerableFiles());

  runApp(const PalabraApp());
}

/// Declares the licences of everything Palabra ships that pub cannot see.
///
/// [LicenseRegistry] harvests LICENSE files from pub packages by itself. Four
/// things here are not pub packages: two font families committed as assets, the
/// Wiktionary-derived dictionary, and the FSRS algorithm vendored into
/// `lib/src/domain/srs/`.
///
/// A licence header in a `.dart` file discharges none of this, because compiled
/// Dart ships no source: MIT requires the notice to travel with the
/// distribution, and CC BY-SA requires the attribution to be reachable by the
/// person holding the app. Both are only true if the text is in the binary —
/// which, for an app that must satisfy attribution with no network, means the
/// full text and not a URL.
void _registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Literata',
    ], await rootBundle.loadString('assets/fonts/OFL-Literata.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Inter',
    ], await rootBundle.loadString('assets/fonts/OFL-Inter.txt'));
    yield LicenseEntryWithLineBreaks(
      const ['Palabra dictionary'],
      [
        dictionaryAttribution(await _bundleMeta()),
        await rootBundle.loadString('assets/legal/CC-BY-SA-4.0.txt'),
      ].join('\n\n'),
    );
    yield LicenseEntryWithLineBreaks(const [
      'FSRS',
    ], await rootBundle.loadString('assets/legal/MIT-fsrs.txt'));
  });
}

/// The shipped bundle's `meta` rows, or empty when they cannot be read.
///
/// Opens a second read-only handle on the bundle rather than reusing the one
/// `PalabraServices` holds, because a [LicenseRegistry] callback runs outside
/// the widget tree: it has no `BuildContext`, so `AppScope` is unreachable from
/// here. The cost is one sqlite open on a page the user deliberately asked for,
/// against the alternative of a constant that goes wrong the day the pipeline
/// is re-run.
///
/// Every failure is the same failure — the numbers are unavailable — and
/// [dictionaryAttribution] states the disclosure without them rather than
/// letting a licence page throw.
Future<Map<String, String>> _bundleMeta() async {
  BundledDictionary? bundle;
  try {
    bundle = await BundledDictionary.open();
    return bundle.meta;
  } catch (error, stack) {
    ErrorLog.installed?.record(error, stack, context: 'license bundle meta');
    return const {};
  } finally {
    // The map is already materialised by the getter above, so closing here
    // leaves nothing dangling — and not closing would leak a handle on every
    // visit to the licence page.
    bundle?.dispose();
  }
}

/// CC BY-SA 4.0 §3(a): creator, source, licence, and a statement of what was
/// changed. In Russian because that is the language of the person who will read
/// it; the licence text itself follows in the original English.
///
/// The full attribution screen (Settings) says the same thing at length. This
/// copy exists so the obligation is discharged by the binary even if that screen
/// is never opened.
///
/// [meta] is the bundle's own manifest table, and the ai-filled counts are read
/// from it for the same reason the screen reads them there: they are a factual
/// claim about the artifact this build actually ships. Hardcoded, they were one
/// pipeline re-run away from making the binary's own CC BY-SA notice — the copy
/// that discharges the obligation — quietly false, with nothing to catch it.
@visibleForTesting
String dictionaryAttribution(Map<String, String> meta) {
  final aiFilled = meta['ai_filled'];
  final senses = meta['senses'];

  // «N из M значений» — genitive plural, which is grammatical for every N, so a
  // rebuilt bundle cannot produce «1 значений». The wording matches
  // `attributionAiFilled` on the attribution screen, and it does NOT claim the
  // rows are independent original work: they are ours, they did not come from
  // Wiktionary, and they go out under the same licence as everything else.
  final disclosure = aiFilled == null || senses == null
      ? 'Часть значений написана моделью при сборке словаря, '
            'а не взята из Викисловаря.'
      : '$aiFilled из $senses значений написаны моделью при сборке словаря, '
            'а не взяты из Викисловаря.';

  return '''
Встроенный испанско-русский словарь Palabra

Источник: Русский Викисловарь (ru.wiktionary.org) и его участники,
извлечение — kaikki.org / Wiktextract.
Лицензия: Creative Commons Attribution-ShareAlike 4.0 International
(CC BY-SA 4.0), https://creativecommons.org/licenses/by-sa/4.0/

Данные изменены: значения отобраны и переформатированы, разметка удалена,
добавлены частотность по учебникам A1-A2 (историческая колонка), частотность
по субтитрам, уровни A1–C2 (оценены ИИ) и формы спряжения.
$disclosure
Весь словарь распространяется под CC BY-SA 4.0.''';
}
