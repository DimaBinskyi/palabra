import 'package:flutter/material.dart';

import '../../app.dart';
import '../../diagnostics/error_log.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// The first-run screen, shown once while `AppSettings.onboardingSeen` is false.
///
/// One editorial page: no carousel, no illustration, no permission prompt, no
/// account, no splash — the brief forbids all of them, and every one of them
/// would delay the only thing this screen is for, which is a single question
/// with three honest answers.
///
/// **The copy says «в учебниках A1–A2», never «самых частых слов испанского».**
/// `frequency_rank` is derived from the owner's *Nuevo español en marcha*
/// textbooks; `pizza` sits around rank 1500, so the broader claim is falsifiable
/// by scrolling the bundle browser for five seconds, and an editorial product's
/// credibility does not survive being caught in the first five minutes.
///
/// The reassurance line is not decoration either: it is the answer to the fear
/// the three buttons create. Imported words land in the Инбокс with a null
/// `due_at`, so nothing is scheduled and nothing will ask anything until the
/// user promotes it — which is precisely what stops «вот вам 500 карточек» on
/// the first morning.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  /// The rank the default choice imports through.
  ///
  /// MEASURED against the shipped bundle: ranks 1–500 yield 496 importable
  /// lemmas, because four of them (`pareja`, `estilo`, `tenis`, `soltero`) have
  /// no usable gloss and a word no exercise can ask about has no business in a
  /// queue of decisions. The progress line reports the real number, not 500.
  static const firstSliceRank = 500;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _busy = false;
  int _done = 0;
  int _total = 0;

  /// Imports `(alreadyImported, toRank]` and lets the gate take over.
  ///
  /// Nothing here navigates. `SeedImporter` sets `onboardingSeen` in the same
  /// transaction as the rows — a first run that imported but did not record it
  /// would offer the whole import again — and `FirstRunGate` is watching that
  /// column, so a committed import IS the transition to the shell.
  Future<void> _import(int toRank) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _done = 0;
      _total = 0;
    });

    final services = AppScope.of(context);
    try {
      await services.importSeed(
        // A high-water mark rather than 0, so this screen tops up rather than
        // duplicates if it is ever reached with something already imported.
        fromRankExclusive: services.initialSettings.seedImportedRank,
        toRankInclusive: toRank,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _done = done;
            _total = total;
          });
        },
      );

      // The import commits `onboardingSeen` on the import isolate's own
      // connection. Re-asserting it here is one idempotent UPDATE, and it is
      // what guarantees the gate flips even if that write's invalidation did
      // not reach this connection's watch.
      await services.settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      // There is no crash reporting in this product; the log is all of it.
      ErrorLog.installed?.record(error, stack, context: 'seed import');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() => _busy = false);
    }
  }

  /// «Пока ничего» — fully recoverable from Settings and from the bundle
  /// browser, which is what makes it a real third option rather than a trap.
  Future<void> _skip() async {
    if (_busy) return;
    setState(() => _busy = true);
    await AppScope.of(context).settings.setOnboardingSeen(value: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bundleWords = _bundleWordCount(context);

    return PalabraScreen(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.xxl),
        children: [
          Text(
            l10n.onboardingTitle,
            style: PalabraTypography.textTheme.headlineLarge,
          ),
          const SizedBox(height: PalabraSpacing.md),
          Text(
            l10n.onboardingBody(bundleWords),
            style: PalabraTypography.gloss,
          ),

          const SizedBox(height: PalabraSpacing.xl),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _import(OnboardingScreen.firstSliceRank),
            child: Text(l10n.onboardingSeed500),
          ),
          const SizedBox(height: PalabraSpacing.sm),
          OutlinedButton(
            onPressed: _busy ? null : () => _import(bundleWords),
            child: Text(l10n.onboardingSeedAll(bundleWords)),
          ),
          const SizedBox(height: PalabraSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : _skip,
              child: Text(l10n.onboardingSeedNone),
            ),
          ),

          if (_busy) ...[
            const SizedBox(height: PalabraSpacing.lg),
            // Determinate, always. «Импортируем…» over an indeterminate spinner
            // is the same screen for two seconds and for twenty, and the 2920
            // choice really does take an order of magnitude longer than the 500
            // one.
            if (_total > 0)
              Text(
                l10n.onboardingImporting(_done, _total),
                style: PalabraTypography.label,
              ),
            const SizedBox(height: PalabraSpacing.sm),
            LinearProgressIndicator(value: _total == 0 ? 0 : _done / _total),
          ],

          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.onboardingReassurance, style: PalabraTypography.gloss),

          const SizedBox(height: PalabraSpacing.xxl),
          for (final line in [
            l10n.onboardingLoopCatch,
            l10n.onboardingLoopTriage,
            l10n.onboardingLoopReturn,
            l10n.onboardingLoopOffline,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.md),
              child: Text(line, style: PalabraTypography.label),
            ),
        ],
      ),
    );
  }

  /// How many words the shipped bundle actually holds.
  ///
  /// Read from the bundle's own `meta` table rather than written into the copy:
  /// every number this screen states is a promise, and a rebuilt bundle must
  /// change the promise without anybody remembering to edit a constant.
  int _bundleWordCount(BuildContext context) {
    final meta = AppScope.of(context).dictionary.meta['lemmas'];
    return int.tryParse(meta ?? '') ?? 0;
  }
}
