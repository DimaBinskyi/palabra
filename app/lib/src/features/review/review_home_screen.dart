import 'dart:async';

// `Column` and `Table` are drift types AND Material widgets; this screen wants
// the widgets. The rest of drift is here for the two side queries below, which
// have no repository method to call: `Sources.capturedAt` and «when does the
// next word come back» are read by nothing else in the app, and inventing a
// repository API for one line each would be a wider seam than the query.
import 'package:drift/drift.dart' hide Column, Table;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/db/app_database.dart' show AppDatabase, AppSetting;
import '../../data/db/tables.dart' show ExerciseType, SourceKind;
import '../../data/queries.dart' show alive, inDictionary;
import '../../data/review_repository.dart';
import '../../data/triage_repository.dart' show InboxCounts;
import '../../diagnostics/error_log.dart';
import '../../domain/time/clock.dart' show Clock;
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../shell/home_shell.dart';
import 'review_session_controller.dart' show SessionSummary;

/// «Сегодня» — the entrance to the daily ritual, and NEVER a nag.
///
/// What is deliberately absent is most of the design: no streak, no daily goal,
/// no XP, no calendar, no chart, no ring, and — the load-bearing one — **no
/// overdue count anywhere**. `ReviewRepository` has no API that returns one and
/// never will: «412 просрочено» is the exact guilt mechanic the brief forbids
/// and the number that makes people delete an app. Every count on this screen
/// describes the session that will actually be served, already bounded by both
/// pacing limits, so the screen can be specific without ever being able to
/// accuse anybody of a debt.
///
/// With every one of those mechanics forbidden, the only return mechanic left
/// is the corpus itself — which is why the «год назад» line is here. It is one
/// bounded query, it costs nothing, and it is the entire emotional argument of
/// the product in one sentence: *this is an archive of the words you have
/// lived with*.
class ReviewHomeScreen extends StatefulWidget {
  const ReviewHomeScreen({super.key});

  /// The five modes, in the order they are offered. Null is the default mix.
  ///
  /// `listening` is not in the list: it ships opt-in and is appended only once
  /// a Spanish voice has been found, which happens in Settings.
  static const modes = <ExerciseType?>[
    null,
    ExerciseType.mcRecognition,
    ExerciseType.typedProduction,
    ExerciseType.cloze,
    // `conjugationDrill` is deliberately absent. It could serve nothing here:
    // `ReviewQueue` filters conjugation units out of every ordinary session, so
    // pinning this mode produced an empty screen and a «пропущено» count.
    // Conjugation has its own mode, with its own tense picker.
  ];

  @override
  State<ReviewHomeScreen> createState() => _ReviewHomeScreenState();
}

class _ReviewHomeScreenState extends State<ReviewHomeScreen> {
  PalabraServices? _services;

  /// Built once, not per build: `watchOverview` owns a 60-second pulse timer,
  /// and re-creating the stream on every rebuild would leak one per rebuild.
  Stream<ReviewOverview>? _overview;

  StreamSubscription<AppSetting>? _settings;
  StreamSubscription<InboxCounts>? _inboxCounts;

  /// The pinned exercise type, mirroring `AppSettings.reviewExerciseType`.
  /// Null is the mix, which is the default.
  ExerciseType? _mode;

  int _inbox = 0;
  int _words = 0;
  _Aside _aside = const _Aside();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;

    _overview = services.review.watchOverview();
    _mode = services.initialSettings.reviewExerciseType;

    unawaited(_settings?.cancel());
    // Followed rather than read once: «Режим по умолчанию» is also editable in
    // Settings, and two screens showing different modes for one column is the
    // kind of bug that only ever reproduces on someone else's phone.
    _settings = services.settings.watch().listen((row) {
      if (mounted) setState(() => _mode = row.reviewExerciseType);
    }, onError: _record);

    unawaited(_inboxCounts?.cancel());
    // The invalidation signal for everything on this screen that is a FUTURE
    // rather than a stream. It is a watched query over `learning_units`, so it
    // fires on every capture, promotion and answer — which is exactly when the
    // word count and the date the next word comes back go stale. Coming back
    // from a finished session is the case that matters.
    _inboxCounts = services.triage.watchCounts().listen((counts) {
      if (!mounted) return;
      setState(() => _inbox = counts.total);
      unawaited(_loadWordCount(services));
      unawaited(_loadAside(services));
    }, onError: _record);
  }

  @override
  void dispose() {
    unawaited(_settings?.cancel());
    unawaited(_inboxCounts?.cancel());
    super.dispose();
  }

  /// A failed side query must not take the screen with it. The last value stays
  /// on screen and the failure goes to the on-device log, which is the whole of
  /// this product's error reporting.
  void _record(Object error, StackTrace stack) =>
      ErrorLog.installed?.record(error, stack, context: 'review home');

  Future<void> _loadWordCount(PalabraServices services) async {
    try {
      // ONE ROW PER LEMMA: a promoted verb owns seven units and is one word.
      final words = await services.vocabulary.wordCount();
      if (mounted) setState(() => _words = words);
    } catch (error, stack) {
      _record(error, stack);
    }
  }

  /// Whether «Аудирование» is offered at all.
  ///
  /// Reads the ALREADY-RESOLVED voice rather than starting the probe, and that
  /// is a deliberate trade. `TtsService.isAvailable` can sit on a platform call
  /// for up to `probeTimeout`, and starting one from the tab every review
  /// begins on would put a three-second timer behind a screen whose whole job
  /// is to be instant — for a mode that is weight 0 in the default mix and
  /// reachable only on purpose.
  ///
  /// So the opt-in happens where the ARB already puts it: «Озвучивание» in
  /// Settings probes, and once a Spanish voice has been found this chip is
  /// here. A device without one never offers a mode that would answer with
  /// silence.
  bool get _listeningOffered => _services?.tts.language != null;

  /// The two facts that are not in [ReviewOverview].
  ///
  /// Both are single bounded reads, done here rather than in a repository
  /// because neither belongs to the review write path: one is the date the next
  /// word comes back, the other is a memory.
  Future<void> _loadAside(PalabraServices services) async {
    try {
      final aside = _Aside(
        nextDue: await _nextDueDate(services),
        yearAgo: await yearAgoWord(
          db: services.db,
          review: services.review,
          clock: services.clock,
        ),
      );
      if (mounted) setState(() => _aside = aside);
    } catch (error, stack) {
      _record(error, stack);
    }
  }

  /// When the next word comes back — «Следующее слово вернётся 15 августа».
  ///
  /// Strictly in the FUTURE. A fresh unit held back by the daily introduction
  /// budget can carry a `due_at` in the past, and «вернётся 12 августа» printed
  /// on the 14th is the app quietly telling the user they are late — which is
  /// the one thing this screen exists not to do.
  Future<DateTime?> _nextDueDate(PalabraServices services) async {
    final db = services.db;
    final units = db.learningUnits;
    final earliest = units.dueAt.min();

    final query = db.selectOnly(units)
      ..addColumns([earliest])
      ..where(
        inDictionary(units) &
            units.dueAt.isBiggerThanValue(services.clock.nowMs()),
      );

    final at = (await query.getSingle()).read(earliest);
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  // --- actions ---------------------------------------------------------------

  Future<void> _setMode(ExerciseType? mode) async {
    final services = _services;
    if (services == null) return;
    setState(() => _mode = mode);
    await services.settings.setReviewExerciseType(mode);
  }

  void _start() => unawaited(
    // Generic in its result so this call site names what it expects back: the
    // summary screen replaces the session route and hands its outcome to it.
    PalabraRoutes.reviewSession<SessionSummary>(context, only: _mode),
  );

  /// «Ещё раз» — today's words again, with the schedule left alone.
  ///
  /// The pinned mode is carried through: a user who wants to drill typing on
  /// words they have already seen today is the exact person this button is for.
  void _startPractice() => unawaited(
    PalabraRoutes.reviewSession<SessionSummary>(
      context,
      only: _mode,
      practice: true,
    ),
  );

  List<ExerciseType?> get _modes => [
    ...ReviewHomeScreen.modes,
    if (_listeningOffered) ExerciseType.listening,
  ];

  String _modeLabel(AppLocalizations l10n, ExerciseType? mode) =>
      switch (mode) {
        null => l10n.reviewModeMix,
        ExerciseType.mcRecognition => l10n.reviewModeRecognition,
        ExerciseType.mcProduction => l10n.reviewModeProduction,
        ExerciseType.typedProduction => l10n.reviewModeProduction,
        ExerciseType.cloze => l10n.reviewModeCloze,
        ExerciseType.conjugationDrill => l10n.reviewModeConjugation,
        ExerciseType.listening => l10n.reviewModeListening,
      };

  // --- build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.reviewTitle,
      gutter: false,
      child: PalabraAsync<ReviewOverview>(
        stream: _overview!,
        builder: (context, overview) => ListView(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.lg,
            PalabraSpacing.gutter,
            PalabraSpacing.xxl,
          ),
          children: [
            if (overview.isEmpty)
              _empty(l10n, overview)
            else ...[
              // ONE editorial line. Not «12 карточек», not a progress bar, and
              // never the overdue count.
              Text(
                l10n.reviewDueLine(overview.sessionSize),
                style: PalabraTypography.gloss,
              ),
              const SizedBox(height: PalabraSpacing.xl),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _start,
                  child: Text(l10n.actionStart),
                ),
              ),
              const SizedBox(height: PalabraSpacing.xxl),
              PalabraSectionLabel(l10n.reviewModeLabel),
              Wrap(
                spacing: PalabraSpacing.sm,
                runSpacing: PalabraSpacing.sm,
                children: [
                  for (final mode in _modes)
                    ChoiceChip(
                      label: Text(_modeLabel(l10n, mode)),
                      selected: _mode == mode,
                      onSelected: (_) => unawaited(_setMode(mode)),
                    ),
                ],
              ),
            ],

            // Offered in BOTH states, and that is the point. With a session
            // still waiting it is a second helping; with the day finished it is
            // the way out of what «На сегодня всё» used to be — a dead end that
            // told a user with fifteen spare minutes to come back tomorrow.
            //
            // It is a text button under the empty state's own sentence rather
            // than a second primary action, because the schedule is still the
            // thing being respected: the day really is clear, and this is
            // deliberately extra.
            if (overview.practiceSize > 0) ...[
              SizedBox(
                height: overview.isEmpty
                    ? PalabraSpacing.xl
                    : PalabraSpacing.xxl,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _startPractice,
                  child: Text(l10n.reviewPracticeAgain),
                ),
              ),
              // Said every time, because it is the only reason accepting this
              // offer is free — and a user cannot see that nothing was written.
              Text(l10n.reviewPracticeHint, style: PalabraTypography.label),
            ],

            // Below the chips and visually apart from them, because it is NOT a
            // peer of theirs: the chips pin how the day's due cards are asked,
            // this opens a different session over a different pool — the verb
            // forms the ordinary queue deliberately never serves. Wording it as
            // one more chip is exactly the mistake that had `conjugationDrill`
            // sitting in that row, pinnable and unable to serve a single card.
            //
            // Always offered, never counted. There is no «N к повторению» beside
            // it on purpose: what is due in the conjugation pool depends on the
            // tenses the user has not chosen yet, and any number here would be
            // answering a question they have not asked.
            const SizedBox(height: PalabraSpacing.xl),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () =>
                    unawaited(PalabraRoutes.conjugationPicker(context)),
                child: Text(l10n.reviewModeConjugationEntry),
              ),
            ),

            const SizedBox(height: PalabraSpacing.xxl),
            // The archive, in three numbers and no adjectives. Tabular figures
            // so a count that ticks does not make the line jitter.
            Text(
              l10n.reviewArchiveLine(
                l10n.wordsCount(_words),
                _inbox,
                overview.activeUnits,
              ),
              style: PalabraTypography.numeric,
            ),

            if (_aside.yearAgo != null) ...[
              const SizedBox(height: PalabraSpacing.xxl),
              _YearAgoLine(
                word: _aside.yearAgo!.word,
                onTap: _aside.yearAgo!.lemmaId == null
                    ? null
                    : () => unawaited(
                        PalabraRoutes.wordCard(
                          context,
                          lemmaId: _aside.yearAgo!.lemmaId!,
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Two empty states, because they need two different sentences.
  ///
  /// Nothing due today is the GOOD outcome and gets a date; nothing active at
  /// all is a missing step with one obvious next action.
  Widget _empty(AppLocalizations l10n, ReviewOverview overview) {
    if (overview.activeUnits == 0) {
      final shell = HomeShellScope.maybeOf(context);
      return PalabraEmptyState(
        title: l10n.reviewNothingActive,
        actionLabel: shell == null ? null : l10n.reviewOpenInbox,
        onAction: shell == null
            ? null
            : () => shell.goToTab(HomeShell.inboxTab),
        padding: EdgeInsets.zero,
      );
    }

    final next = _aside.nextDue;
    return PalabraEmptyState(
      title: next == null
          ? l10n.reviewNothingDueEver
          : l10n.reviewNothingDue(next),
      padding: EdgeInsets.zero,
    );
  }
}

/// Source kinds that mean the USER met the word, as «поймали» claims.
///
/// A bulk import is not a memory. The level importer stamps every row it
/// creates `catalogLevel` with ONE `capturedAt` — thousands of them for a big
/// level — so an unfiltered anniversary window says «год назад вы поймали
/// слово» about a word the user never caught, picks it over the ones they
/// did, and would say it about the same import for a week every year.
/// `catalogLevel` is excluded on that ground. `lesson` and `pdfImport` are
/// excluded too, but for a different reason: no code writes either value any
/// more — `lesson` was the deleted seed importer's stamp, `pdfImport` a cut
/// feature — and both enum values survive only for rows an earlier build may
/// already have written.
const _caughtByHand = [
  SourceKind.manual,
  SourceKind.photo,
  SourceKind.conversation,
  SourceKind.chat,
  SourceKind.topic,
];

/// Sources considered before the line gives up.
///
/// More than one because the newest capture in the window need not be
/// renderable: [ReviewRepository.loadCandidates] hydrates only units that are
/// in «Словарь», so a word still sitting in the Inbox — or one the user has
/// suspended or deleted — resolves to nothing. Taking the newest row and
/// stopping there turns any of those into a blank line on a morning when there
/// IS something true to say.
const _yearAgoDepth = 12;

/// The word «Год назад вы поймали слово *madrugada*» names, or null.
///
/// A window rather than an exact day, because a day with no capture in it would
/// show nothing at all — and this line is the only reason to open the app on a
/// morning when nothing is due.
///
/// Two rules make it truthful, and it renders only when both hold: the source
/// is one the user created themselves ([_caughtByHand]), and it hydrates to a
/// word that is actually in «Словарь». Otherwise this returns null and the line
/// is absent, which is the correct outcome — the alternative is a sentence
/// about somebody else's import, or an empty one.
///
/// Top-level and narrow in its arguments so the rule can be tested as the rule
/// rather than through a pumped widget tree.
@visibleForTesting
Future<({String word, String? lemmaId})?> yearAgoWord({
  required AppDatabase db,
  required ReviewRepository review,
  required Clock clock,
}) async {
  final now = DateTime.fromMillisecondsSinceEpoch(clock.nowMs());
  final anniversary = DateTime(now.year - 1, now.month, now.day);
  final from = anniversary.subtract(const Duration(days: 3));
  final to = anniversary.add(const Duration(days: 4));

  final sources = db.sources;
  final rows =
      await (db.select(sources)
            ..where(
              (s) =>
                  alive(s) &
                  s.kind.isInValues(_caughtByHand) &
                  s.capturedAt.isBetweenValues(
                    from.millisecondsSinceEpoch,
                    to.millisecondsSinceEpoch,
                  ),
            )
            ..orderBy([
              (s) => OrderingTerm.desc(s.capturedAt),
              // A total order: several captures can share a timestamp to the
              // millisecond, and a line that names a different one on every
              // rebuild is a line the user cannot trust.
              (s) => OrderingTerm.asc(s.id),
            ])
            ..limit(_yearAgoDepth))
          .get();
  if (rows.isEmpty) return null;

  // One hydration for all of them, newest first, deduplicated — the same word
  // met three times that week is one candidate, not three.
  final unitIds = <String>[];
  for (final row in rows) {
    if (!unitIds.contains(row.learningUnitId)) unitIds.add(row.learningUnitId);
  }

  // Reuses the batched hydration rather than re-deriving the headword with a
  // second set of joins that would have to agree with it. It returns candidates
  // in the order asked and simply omits what it cannot resolve, so the first
  // survivor is the newest word there is anything true to say about.
  for (final candidate in await review.loadCandidates(unitIds)) {
    final word = candidate.targetSurface;
    if (word != null && word.isNotEmpty) {
      return (word: word, lemmaId: candidate.lemmaId);
    }
  }
  return null;
}

/// «Год назад вы поймали слово *madrugada*».
///
/// The word is a separate `SpanishText` rather than interpolated into the
/// sentence, so it keeps the italic serif every Spanish string in this app has.
class _YearAgoLine extends StatelessWidget {
  const _YearAgoLine({required this.word, this.onTap});

  final String word;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: PalabraSpacing.cardRadius,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: PalabraSpacing.xs,
        children: [
          Text(l10n.reviewYearAgo, style: PalabraTypography.gloss),
          SpanishText(word, size: SpanishTextSize.inline),
        ],
      ),
    );
  }
}

/// The two side facts, so one `setState` publishes both.
class _Aside {
  const _Aside({this.nextDue, this.yearAgo});

  /// When the next word comes back, or null when nothing is scheduled ahead.
  final DateTime? nextDue;

  final ({String word, String? lemmaId})? yearAgo;
}
