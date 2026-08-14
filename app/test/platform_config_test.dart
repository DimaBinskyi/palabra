import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/main.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';

/// Platform configuration and licence obligations — the two classes of defect
/// that no screenshot, no `flutter analyze` run and no widget test can catch,
/// because both live outside Dart.
///
/// What is deliberately NOT here: the MERGED release manifest. A Dart test
/// cannot produce one; it is an output of a real Gradle build, and
/// `tools/verify_release.sh` checks it there. This file pins the SOURCE that
/// build reads, which is the only half a test can honestly own.
void main() {
  group('android manifest', () {
    test('the TTS engine is declared as a package-visibility query', () {
      // Android 11 (API 30) package visibility hides every other installed
      // package from us unless we declare an intent that matches it. The system
      // speech engine is another package, so without this query `TextToSpeech`
      // binds to nothing: `isLanguageInstalled('es-ES')` answers false on a
      // phone with Google TTS and a Spanish voice installed, `TtsService`
      // resolves `isAvailable` to false, the word card hides tap-to-hear and
      // the opt-in listening exercise can never be selected.
      //
      // The app targets SDK 36, so this applies to every device it can run on
      // that matters — and the failure is SILENT: the feature simply is not
      // there, on the developer's own phone too. flutter_tts declares no query
      // of its own (its manifest is a bare package name), so it is ours.
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');

      expect(
        RegExp(
          r'<queries>.*<intent>\s*'
          r'<action android:name="android\.intent\.action\.TTS_SERVICE"\s*/>'
          r'\s*</intent>.*</queries>',
        ).hasMatch(manifest),
        isTrue,
        reason:
            'without the TTS_SERVICE query, targetSdk 36 hides the speech '
            'engine and every audio affordance disappears',
      );
    });

    test('the queries block is not lost to a plugin merge', () {
      // `tools:node="remove"` on INTERNET is the only manifest-merger
      // instruction this app gives. If a later edit ever put `tools:node` on
      // `<queries>`, the merger would drop the TTS query without a word, so the
      // marker is asserted to be nowhere near it.
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      final queries = manifest.substring(manifest.indexOf('<queries>'));
      expect(queries, isNot(contains('tools:node')));
    });
  });

  group('licence obligations', () {
    test('the MIT notice is upstream\'s, character for character', () {
      // MIT §"The above copyright notice ... shall be included": the notice
      // travels VERBATIM or the condition is not met. This asset once read
      // «Copyright (c) 2022 open-spaced-repetition» — the pub package's *name*,
      // not the copyright holder's — which is a paraphrase of the one line the
      // licence does not permit paraphrasing.
      final notice = File('assets/legal/MIT-fsrs.txt').readAsStringSync();

      expect(notice, contains('Copyright (c) 2022 Open Spaced Repetition'));
      expect(
        notice,
        isNot(contains('open-spaced-repetition')),
        reason: 'the package name is not the copyright holder',
      );
      expect(notice, startsWith('MIT License\n'));
      expect(
        notice,
        contains(
          'The above copyright notice and this permission notice shall be '
          'included in all\ncopies or substantial portions of the Software.',
        ),
      );

      // And, when the machine running the tests still has the package cached,
      // the whole file byte for byte against the source it was copied from.
      // Skipped rather than failed where the cache is absent: a missing
      // pub-cache is not a licence violation, and the assertions above are the
      // ones that hold everywhere.
      final upstream = File(
        '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/'
        'fsrs-2.0.1/LICENSE',
      );
      if (upstream.existsSync()) {
        expect(
          notice,
          upstream.readAsStringSync(),
          reason: 'assets/legal/MIT-fsrs.txt must be a copy, not a rewrite',
        );
      }
    });

    test('the CC BY-SA notice states counts, not a memory of them', () {
      // The binary's own attribution — the copy that discharges §3(a) whether
      // or not the attribution screen is ever opened — used to hardcode «204
      // значения из 5272». Those numbers are properties of the bundle, and the
      // bundle is rebuilt by a pipeline that has no idea this string exists.
      final notice = dictionaryAttribution(const {
        'ai_filled': '7',
        'senses': '9',
      });

      expect(notice, contains('7 из 9 значений'));
      expect(notice, isNot(contains('204')));
      expect(notice, isNot(contains('5272')));
    });

    test('the notice matches the bundle actually shipped', () {
      // The assertion the hardcoded string could not make: the numbers in the
      // notice ARE the numbers in the artifact that ships next to it.
      final bundle = BundledDictionary.fromFile(
        'assets/dictionary/dictionary.sqlite',
      );
      addTearDown(bundle.dispose);

      final meta = bundle.meta;
      final notice = dictionaryAttribution(meta);

      expect(meta['ai_filled'], isNotNull);
      expect(meta['senses'], isNotNull);
      expect(
        notice,
        contains('${meta['ai_filled']} из ${meta['senses']} значений'),
      );

      // The other five §3(a) elements, which do not come from `meta` and must
      // not quietly disappear from the licence page.
      expect(notice, contains('Русский Викисловарь'));
      expect(notice, contains('kaikki.org / Wiktextract'));
      expect(notice, contains('CC BY-SA 4.0'));
      expect(
        notice,
        contains('https://creativecommons.org/licenses/by-sa/4.0/'),
      );
      expect(notice, contains('Данные изменены'));
    });

    test('an unreadable bundle degrades to a notice without numbers', () {
      // A licence page must never throw, and «значения из » with two holes in
      // it would be worse than no number at all. The disclosure itself — that
      // some senses were written by a model and not taken from Wiktionary —
      // survives, because that is the part with a legal reason to be there.
      final notice = dictionaryAttribution(const {});

      expect(notice, contains('Часть значений написана моделью'));
      expect(notice, contains('а не взята из Викисловаря'));
      expect(notice, isNot(contains('значений написаны')));
      expect(RegExp(r'\d+ из \d+').hasMatch(notice), isFalse);
    });
  });
}
