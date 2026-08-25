import 'package:flutter/material.dart';

import '../app.dart';
import '../data/backup/archive_service.dart';
import '../data/db/tables.dart' show ExerciseType;
import '../domain/conjugation/conjugation_paradigm.dart';
import '../features/review/conjugation_picker_screen.dart';
import '../features/review/review_session_controller.dart' show SessionSummary;
import '../features/review/review_session_screen.dart';
import '../features/review/review_summary_screen.dart';
import '../features/settings/attribution_screen.dart';
import '../features/settings/backup_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/vocabulary/bundle_browse_screen.dart';
import '../features/vocabulary/word_card_screen.dart';
import '../l10n/generated/app_localizations.dart';
import '../ui/palabra_scaffold.dart';

/// Every route in the app, as typed functions.
///
/// No named routes, no `onGenerateRoute`, no router package. Two of these need
/// to RETURN a value (a finished review session, a completed restore), which
/// `Navigator.push<T>` gives for free and a URL-shaped router gives only through
/// a callback or a second store; and the future Share-Sheet/Siri entry points
/// deliver a STRING over a method channel rather than a URL, which the shell
/// handles with `HomeShellScope.captureText`. So a router would be carrying its
/// weight for nothing.
///
/// **Everything pushes on the ROOT navigator.** A deep route has to cover the
/// `NavigationBar`: a review session with a visible tab bar is an invitation to
/// abandon it halfway, and a word card that lets you switch tabs on top of
/// itself is a back stack nobody can predict.
///
/// ---
///
/// **Wave 5 wiring.** The four tab screens and the six pushed screens land in
/// Wave 5, and until they do every destination below resolves to
/// [_PendingScreen] — a correctly-titled, correctly-themed page with an empty
/// body. Each is ONE line to swap, and the line is marked. The owners are:
/// `wordCard`, `bundleBrowse` → T5.3; `reviewSession`, `showSummary` → T5.4;
/// `settings`, `attribution`, `backup` → T5.5. [licenses] is already real —
/// `showLicensePage` is Flutter's own screen and the four bundled licences are
/// registered in `main()`.
abstract final class PalabraRoutes {
  /// The full record of one lemma. `highlightUnitId` scrolls to and marks the
  /// unit the caller came from — the sense a review just asked about, or the
  /// conjugation form an Inbox row named.
  static Future<void> wordCard(
    BuildContext context, {
    required String lemmaId,
    String? highlightUnitId,
  }) {
    return _push<void>(
      context,
      (context) =>
          WordCardScreen(lemmaId: lemmaId, highlightUnitId: highlightUnitId),
    );
  }

  /// A review session, full screen, deliberately over the tab bar.
  ///
  /// [only] restricts the session to one exercise type — the mode selector on
  /// «Сегодня», and the opt-in listening drill. [practice] runs today's words a
  /// second time without touching the schedule — «Ещё раз». [conjugation] runs
  /// the standalone conjugation mode over the tenses it names, which is the one
  /// session that draws forms rather than meanings.
  ///
  /// Generic in its result so the caller names the summary type it expects
  /// (`reviewSession<SessionSummary>(context)`): the session controller and the
  /// summary screen are two different tasks' files, and a route helper that
  /// hard-coded either would make this file depend on both.
  static Future<T?> reviewSession<T extends Object>(
    BuildContext context, {
    ExerciseType? only,
    bool practice = false,
    ConjugationDrillFilter? conjugation,
  }) {
    return _push<T>(
      context,
      (context) => ReviewSessionScreen(
        only: only,
        practice: practice,
        conjugation: conjugation,
      ),
    );
  }

  /// The conjugation mode's own screen: pick the tenses, then start.
  ///
  /// A screen and not a sheet on «Сегодня»: the tense list is 21 rows plus a
  /// filter, and it is the one place the whole paradigm is chosen from.
  static Future<void> conjugationPicker(BuildContext context) =>
      _push<void>(context, (context) => const ConjugationPickerScreen());

  /// The summary of a finished session.
  ///
  /// `pushReplacement`, so Back from a summary cannot re-enter a session that
  /// has already committed every one of its answers. [outcome] is handed to the
  /// replaced route's result, which is what makes [reviewSession] complete with
  /// the summary instead of with null.
  static Future<void> showSummary<T extends Object>(
    BuildContext context,
    T outcome,
  ) {
    return Navigator.of(context, rootNavigator: true).pushReplacement<void, T>(
      MaterialPageRoute<void>(
        // The signature stays generic so this file does not name the session's
        // types in its API; the one narrowing is here, and an outcome of any
        // other shape still lands on a titled page rather than crashing the
        // route a user has just finished a session in.
        builder: _carryScope(
          context,
          (context) => outcome is SessionSummary
              ? ReviewSummaryScreen(summary: outcome)
              : _PendingScreen(AppLocalizations.of(context).reviewTitle),
        ),
      ),
      result: outcome,
    );
  }

  static Future<void> settings(BuildContext context) =>
      _push<void>(context, (context) => const SettingsScreen());

  static Future<void> attribution(BuildContext context) =>
      _push<void>(context, (context) => const AttributionScreen());

  /// Export and restore. Returns when the sheet is closed; a restore that
  /// actually happened has closed the database, so the caller rebuilds the
  /// whole service graph rather than trusting a boolean.
  static Future<void> backup(BuildContext context) =>
      _push<void>(context, (context) => const BackupScreen());

  /// «Каталог» — the permanent path to every word a level import has not
  /// already taken.
  static Future<void> bundleBrowse(BuildContext context) {
    return _push<void>(context, (context) => const BundleBrowseScreen());
  }

  /// Flutter's own licence page, over the licences `main()` registered.
  ///
  /// Not a placeholder and not worth reimplementing: it already renders the
  /// four bundled entries (both fonts, the CC BY-SA dictionary, vendored FSRS)
  /// plus every pub package, in the app's own theme.
  static void licenses(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showLicensePage(
      context: context,
      applicationName: l10n.appTitle,
      applicationVersion: ArchiveService.currentAppVersion,
      applicationLegalese: l10n.attributionRedistribution,
      useRootNavigator: true,
    );
  }

  static Future<T?> _push<T>(BuildContext context, WidgetBuilder builder) =>
      Navigator.of(
        context,
        rootNavigator: true,
      ).push<T>(MaterialPageRoute<T>(builder: _carryScope(context, builder)));

  /// Re-publishes the service graph inside a route pushed on the ROOT navigator.
  ///
  /// `AppScope` is installed inside `MaterialApp.home`, and a pushed route is a
  /// SIBLING of home under the same `Navigator` rather than a descendant of it
  /// — so `AppScope.of` returns null in every screen below and each of them
  /// crashes on its first frame. Reading the services from the PUSHING context
  /// (which is inside the shell, and therefore inside the scope) and handing
  /// them to the new route is the one-line crossing.
  ///
  /// Separate from [_push] because `showSummary` pushes by REPLACEMENT and has
  /// to make the same crossing.
  static WidgetBuilder _carryScope(
    BuildContext context,
    WidgetBuilder builder,
  ) {
    final services = AppScope.of(context);
    return (context) => AppScope(services: services, child: builder(context));
  }
}

/// A destination whose screen lands in Wave 5.
///
/// Deliberately a real, titled, themed page rather than a red banner or an
/// exception: the routes above are the API four other tasks build against, and
/// they have to be callable — and tappable — before the screens behind them
/// exist. The body is empty because there is nothing honest to put in it.
class _PendingScreen extends StatelessWidget {
  const _PendingScreen(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      PalabraScreen(title: title, child: const SizedBox.expand());
}
