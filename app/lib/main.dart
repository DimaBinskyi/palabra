import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'src/app.dart';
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
    yield LicenseEntryWithLineBreaks(
      const ['Literata'],
      await rootBundle.loadString('assets/fonts/OFL-Literata.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Inter'],
      await rootBundle.loadString('assets/fonts/OFL-Inter.txt'),
    );
    yield LicenseEntryWithLineBreaks(const ['Palabra dictionary'], [
      _dictionaryAttribution,
      await rootBundle.loadString('assets/legal/CC-BY-SA-4.0.txt'),
    ].join('\n\n'));
    yield LicenseEntryWithLineBreaks(
      const ['FSRS'],
      await rootBundle.loadString('assets/legal/MIT-fsrs.txt'),
    );
  });
}

/// CC BY-SA 4.0 §3(a): creator, source, licence, and a statement of what was
/// changed. In Russian because that is the language of the person who will read
/// it; the licence text itself follows in the original English.
///
/// The full attribution screen (Settings) says the same thing at length. This
/// copy exists so the obligation is discharged by the binary even if that screen
/// is never opened.
const _dictionaryAttribution = '''
Встроенный испанско-русский словарь Palabra

Источник: Русский Викисловарь (ru.wiktionary.org) и его участники,
извлечение — kaikki.org / Wiktextract.
Лицензия: Creative Commons Attribution-ShareAlike 4.0 International
(CC BY-SA 4.0), https://creativecommons.org/licenses/by-sa/4.0/

Данные изменены: значения отобраны и переформатированы, разметка удалена,
добавлены частотность по учебникам A1-A2 и формы спряжения. 204 значения
из 5272 написаны моделью при сборке словаря, а не взяты из Викисловаря.
Весь словарь распространяется под CC BY-SA 4.0.''';
