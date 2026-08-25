import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Three claims in `app_ru.arb` are load-bearing enough to be tested like
/// code, because all three are *checkable by the user* and each was wrong (or
/// became wrong) once.
///
///  1. **The network claim.** «Ни один байт не уходит в сеть» was false three
///     ways, all of them deliberate features: the app opts its database into
///     platform backup, so Google One / iCloud upload it; the export leaves
///     through the system share sheet; and on Android the system TTS engine may
///     fetch a voice when the user taps «Произнести». `DECISIONS.md` states the
///     rule that follows — the app may claim **it** makes no network calls and
///     must not claim that no network activity can result from using it — so
///     every string that mentions the network has to name its subject.
///
///  2. **The frequency claim.** One honest source exists now: `freq_global`,
///     the v3 subtitle-corpus frequency that drives every sort, rank label and
///     distractor window in the app, and any claim about which Spanish words
///     are common must say «в субтитр…». `frequency_rank`, the retired
///     textbook rank, stays in the database as plumbing but renders nowhere —
///     a string may no longer cite it to qualify a frequency claim.
///
///  3. **The level claim.** CEFR levels A1–C2 are our own AI estimate,
///     calibrated by subtitle frequency — not an Instituto Cervantes product
///     and not a certificate. Any string that names the levels beyond a bare
///     label has to credit the AI assignment («ИИ», «оценены»), or a user who
///     fails a real A2 exam after «finishing A2» here was misled.
///
/// This is a *string* test rather than a widget test on purpose: the ARB is the
/// single source of every user-facing string, and a claim that is retyped into
/// a new key next month has to fail here too, on a surface nobody has written
/// yet.
void main() {
  final arb = _userFacingStrings();

  group('the network claim', () {
    test('no string says a byte never leaves', () {
      // The exact sentence that shipped, and the shape of it. Both onboarding
      // and Settings carried it; either one is a promise the OS breaks on the
      // user's behalf every night.
      final absolute = RegExp(
        r'ни один байт|'
        r'ни одного байта|'
        r'ничего не (уходит|уходят|уйдёт|передаётся)|'
        r'никуда не (уходит|уходят|уйдёт|передаётся)',
        caseSensitive: false,
      );

      for (final entry in arb.entries) {
        expect(
          absolute.hasMatch(entry.value),
          isFalse,
          reason:
              '${entry.key}: «${entry.value}» claims that nothing at all leaves '
              'the device. Platform backup, the share-sheet export and the '
              'system TTS voice all make that false. Scope the claim to the '
              'app.',
        );
      }
    });

    test('every string that mentions the network names the app as its subject', () {
      // The subject is what makes the sentence true or false. «Приложение в
      // сеть не ходит» is a fact about our code; the same sentence without a
      // subject is a fact about the OS, which we do not control.
      final mentionsNetwork = RegExp(r'в сеть|офлайн|онлайн|интернет');

      for (final entry in arb.entries) {
        if (!mentionsNetwork.hasMatch(entry.value)) continue;
        expect(
          entry.value,
          contains('приложени'),
          reason:
              '${entry.key}: «${entry.value}» talks about the network without '
              'saying who is doing it. The app is the only subject we can '
              'speak for.',
        );
      }
    });

    test('both honesty strings name the two ways words do leave', () {
      // Naming the exits is what makes the qualified claim STRONGER than the
      // absolute one: the user can check both of them, and both are theirs.
      for (final key in const ['onboardingLoopOffline', 'settingsHonesty']) {
        final value = arb[key]!;
        expect(
          value,
          contains('копи'),
          reason: '$key must name the backup, which is bytes leaving.',
        );
        expect(
          value,
          contains('экспорт'),
          reason: '$key must name the export, which is bytes leaving.',
        );
      }

      // Settings is the screen whose whole subject is where the data lives, so
      // it names the services by name rather than gesturing at "the system".
      expect(arb['settingsHonesty'], contains('Google One'));
      expect(arb['settingsHonesty'], contains('iCloud'));
    });
  });

  group('the frequency claim', () {
    /// Keys whose «частот…» is about the DATA, not about which Spanish words
    /// are common — and the reason each is exempt.
    const exempt = <String, String>{
      'attributionModified':
          'CC BY-SA §3(a) list of what we changed in the dump: we added a '
          'frequency column. It claims nothing about Spanish.',
    };

    test('no string claims frequency without saying whose', () {
      final claimsFrequency = RegExp(r'част[ыоёе]');
      // One source left: the subtitle corpus. Letting «учебник» qualify a
      // claim again would allow a future string to cite a textbook the app
      // no longer contains.
      final qualified = RegExp(r'субтитр');

      for (final entry in arb.entries) {
        if (!claimsFrequency.hasMatch(entry.value)) continue;
        if (exempt.containsKey(entry.key)) continue;
        expect(
          qualified.hasMatch(entry.value),
          isTrue,
          reason:
              '${entry.key}: «${entry.value}» — say whose frequency: '
              '«в субтитр…» (freq_global).',
        );
      }
    });

    test('nothing user-facing mentions the textbook at all', () {
      // `attributionModified` is exempt for the same reason as above: the
      // CC BY-SA §3(a) notice has to name `frequency_rank`'s A1-A2-textbook
      // provenance, because the column still ships in the artifact. Dropping
      // that fact would make the notice understated, which is its own kind
      // of false.
      for (final entry in arb.entries) {
        if (exempt.containsKey(entry.key)) continue;
        expect(
          entry.value.toLowerCase().contains('учебник'),
          isFalse,
          reason:
              '${entry.key}: «${entry.value}» names a textbook the app no '
              'longer imports from or ranks by.',
        );
      }
    });
  });

  group('the level claim', () {
    /// Keys that name CEFR levels without asserting anything about their
    /// provenance — a bare title or an instruction to flip a switch, never a
    /// claim a user could hold the app to.
    const exempt = <String, String>{
      'levelsTitle': 'The screen title, «Уровни» — a label, not a claim.',
      'levelsEnableHint':
          'Explains what enabling a level does, not where levels come from.',
    };

    test('every string naming CEFR levels credits the AI assignment', () {
      // The levels are our own AI judgement calibrated by frequency — not an
      // Instituto Cervantes product. A user who fails a DELE A2 word quiz
      // after «finishing A2» here must not have been promised otherwise.
      final mentionsLevels = RegExp(r'уровн|CEFR|[AБ]1–C2');
      final credited = RegExp(r'ИИ|оцен');

      for (final entry in arb.entries) {
        if (!mentionsLevels.hasMatch(entry.value)) continue;
        if (!entry.key.startsWith('levels') &&
            entry.key != 'onboardingLevelsBody') {
          continue; // labels like «A1» alone carry no claim
        }
        if (exempt.containsKey(entry.key)) continue;
        expect(
          credited.hasMatch(entry.value),
          isTrue,
          reason:
              '${entry.key}: «${entry.value}» presents CEFR levels without '
              'saying they are our AI-assigned estimate.',
        );
      }
    });

    test('the reassurance promises the Инбокс, not a paced schedule', () {
      // Level words land untriaged in the Инбокс — nothing is scheduled
      // until the user promotes. The old sentence promised a daily drip,
      // which was true for the retired direct-to-queue feed and is false
      // now; a promise of pacing where there is no pacing is the same class
      // of lie in the other direction.
      expect(arb['onboardingReassurance'], contains('инбокс'));
      expect(arb['onboardingReassurance'], isNot(contains('в день')));
    });
  });

  group('the first-run choice', () {
    test(
      'the empty start is named for what it is, not for what it declines',
      () {
        // «Пока ничего» framed the product's own premise — you learn the words
        // you catch — as a refusal of the real offer.
        final value = arb['onboardingSeedNone']!;
        expect(value, contains('свои'));
        expect(value, isNot(contains('Пока ничего')));
      },
    );
  });
}

/// Every user-facing value in the ARB, without the `@`-prefixed metadata.
///
/// The metadata is skipped deliberately: `@@x-notes` and several `description`
/// fields quote the forbidden phrasings verbatim in order to forbid them, and a
/// test that could not tell a rule from a violation would push those
/// explanations out of the file.
Map<String, String> _userFacingStrings() {
  final decoded = jsonDecode(
    File('lib/src/l10n/app_ru.arb').readAsStringSync(),
  ) as Map<String, Object?>;
  return {
    for (final entry in decoded.entries)
      if (!entry.key.startsWith('@') && entry.value is String)
        entry.key: entry.value! as String,
  };
}
