import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/review_repository.dart';
import '../../data/triage_repository.dart';
import '../../data/vocabulary_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../capture/capture_screen.dart';

/// The four tabs, and everything that is true of all of them.
///
/// Order and labels are fixed: 0 Слово · 1 Сегодня · 2 Инбокс · 3 Словарь. Tab 0
/// is capture and capture is home, because the product's benchmark is that
/// catching a word beats opening Apple Notes — which is only true if the launch
/// destination is a focused cursor.
///
/// **Cold start always lands on tab 0.** The selected tab is deliberately not
/// persisted: a launch destination that moves is disorienting, and one that
/// moves to yesterday's tab costs the benchmark every time.
///
/// **Settings is not a fifth tab.** It lives behind the gear on «Словарь», which
/// is this product's library; a tab is a place you go to do something, and
/// settings is not a verb.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Tab indices, public so `HomeShellScope.goToTab` call sites elsewhere read
  /// as intent rather than as a magic number.
  static const captureTab = 0;
  static const reviewTab = 1;
  static const inboxTab = 2;
  static const dictionaryTab = 3;

  static const tabCount = 4;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// Tabs that have ever been selected. See [_tab].
  final Set<int> _materialised = {HomeShell.captureTab};

  int _index = HomeShell.captureTab;
  String? _pendingCaptureText;

  PalabraServices? _services;
  StreamSubscription<int>? _dueBadge;
  StreamSubscription<InboxCounts>? _inboxBadge;
  int _dueCount = 0;
  int _inboxCount = 0;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onPause: _onPause, onResume: _onResume);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_unsubscribe());
    _subscribe();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_unsubscribe());
    super.dispose();
  }

  // --- badges ---------------------------------------------------------------

  /// Subscribes the two nav badges.
  ///
  /// Explicit subscriptions rather than a `StreamBuilder`, because their
  /// lifetime is the thing being managed: `watchDueCount` is time-dependent and
  /// therefore carries a 60-second pulse (`mergeWithPulse`), and a timer that
  /// keeps firing in the background wakes the database once a minute for a
  /// number nobody can see.
  void _subscribe() {
    final services = _services;
    if (services == null || _dueBadge != null) return;

    _dueBadge = services.review.watchDueCount().listen((value) {
      if (mounted) setState(() => _dueCount = value);
    }, onError: _recordBadgeFailure);

    _inboxBadge = services.triage.watchCounts().listen((counts) {
      if (mounted) setState(() => _inboxCount = counts.total);
    }, onError: _recordBadgeFailure);
  }

  Future<void> _unsubscribe() async {
    final due = _dueBadge;
    final inbox = _inboxBadge;
    _dueBadge = null;
    _inboxBadge = null;
    await due?.cancel();
    await inbox?.cancel();
  }

  /// A badge that fails must not take the app with it. The last value stays on
  /// screen and the failure goes to the on-device log, which is the whole of
  /// this product's error reporting.
  void _recordBadgeFailure(Object error, StackTrace stack) =>
      ErrorLog.installed?.record(error, stack, context: 'nav badge');

  void _onPause() {
    unawaited(_unsubscribe());
    // Backgrounding is exactly when a platform backup runs, and a copy taken
    // beside a half-written WAL is a database missing the last session.
    unawaited(_services?.checkpoint() ?? Future<void>.value());
  }

  /// Both streams emit as soon as they are listened to, so nothing is stale for
  /// longer than a query after coming back.
  void _onResume() => _subscribe();

  // --- navigation -----------------------------------------------------------

  void _goToTab(int index) {
    if (index == _index) return;
    // The capture field keeps focus while its tab is offstage, so without this
    // the software keyboard follows the user to the Инбокс. Dropping focus here
    // is also what lets the capture screen own "autofocus when my tab becomes
    // selected and the field is empty" without fighting the shell for it.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _index = index;
      _materialised.add(index);
    });
  }

  /// The Share-Sheet / Siri seam.
  ///
  /// A future system entry point delivers a STRING over a method channel — not
  /// a URL — so it lands here, and the capture screen reads it out of the scope
  /// on its next build. That is the entire reason this product needs no router.
  void _captureText(String prefill) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _pendingCaptureText = prefill;
      _index = HomeShell.captureTab;
      _materialised.add(HomeShell.captureTab);
    });
  }

  void _consumeCaptureText() {
    if (_pendingCaptureText == null) return;
    setState(() => _pendingCaptureText = null);
  }

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return HomeShellScope(
      selectedTab: _index,
      pendingCaptureText: _pendingCaptureText,
      goToTab: _goToTab,
      captureText: _captureText,
      consumeCaptureText: _consumeCaptureText,
      child: PopScope(
        // Android back on a deep tab returns to Слово before it leaves the app.
        // Backing out of Palabra from the Инбокс, with the capture field one tap
        // away, is a gesture nobody means.
        canPop: _index == HomeShell.captureTab,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _goToTab(HomeShell.captureTab);
        },
        child: Scaffold(
          body: IndexedStack(
            index: _index,
            children: [for (var i = 0; i < HomeShell.tabCount; i++) _tab(i)],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _goToTab,
            destinations: [
              _destination(
                icon: Icons.edit_outlined,
                selectedIcon: Icons.edit,
                label: l10n.tabCapture,
              ),
              _destination(
                icon: Icons.wb_twilight_outlined,
                selectedIcon: Icons.wb_twilight,
                label: l10n.tabReview,
                badge: _dueCount,
              ),
              _destination(
                icon: Icons.inbox_outlined,
                selectedIcon: Icons.inbox,
                label: l10n.tabInbox,
                badge: _inboxCount,
              ),
              _destination(
                icon: Icons.menu_book_outlined,
                selectedIcon: Icons.menu_book,
                label: l10n.tabDictionary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One tab's subtree, built on first visit and kept alive afterwards.
  ///
  /// This is the lazy half of the lazy `IndexedStack`: a plain one builds all
  /// four subtrees at launch, which would pay for four live database queries
  /// before the first frame of a screen whose whole promise is speed. Keeping
  /// them alive after the first visit is the other half — it is what preserves
  /// scroll offsets and half-typed capture text across a tab switch.
  Widget _tab(int index) {
    if (!_materialised.contains(index)) return const SizedBox.shrink();
    return switch (index) {
      HomeShell.captureTab => const CaptureScreen(),
      HomeShell.reviewTab => const _TodayTab(),
      HomeShell.inboxTab => const _InboxTab(),
      _ => const _DictionaryTab(),
    };
  }

  NavigationDestination _destination({
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    int badge = 0,
  }) => NavigationDestination(
    icon: _NavBadge(count: badge, child: Icon(icon)),
    selectedIcon: _NavBadge(count: badge, child: Icon(selectedIcon)),
    label: label,
  );
}

/// A count on a tab, or nothing at all.
///
/// Sage with espresso numerals, from `badgeTheme` — never red, never a bare dot,
/// never animated. Material's default is `colorScheme.error`, and a red badge is
/// a manipulation device where a sage one is a fact; a dot with no number says
/// "unfinished business", which is exactly the FOMO the brief forbids.
///
/// Note what these numbers ARE. The Сегодня badge is the size of the session
/// that would be served — already bounded by both pacing limits — and never the
/// overdue count, which has no API in this app and never will.
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Badge.count(count: count, isLabelVisible: count > 0, child: child);
}

/// The shell, reachable from anything inside it.
///
/// Implements [PalabraShellMarker] so `PalabraMessenger` can tell a tab page
/// from a pushed route: a floating snackbar sits at the bottom of the enclosing
/// `Scaffold`, which inside the shell is BEHIND the `NavigationBar` — so the
/// capture confirmation, the most-seen message in the product, would be
/// invisible in exactly the place it matters.
class HomeShellScope extends InheritedWidget implements PalabraShellMarker {
  const HomeShellScope({
    required this.selectedTab,
    required this.pendingCaptureText,
    required this.goToTab,
    required this.captureText,
    required this.consumeCaptureText,
    required super.child,
    super.key,
  });

  final int selectedTab;

  /// Text handed in by [captureText] and not yet taken by the capture screen.
  ///
  /// Read on build and cleared with [consumeCaptureText], so it survives the
  /// rebuild that switching tabs causes and is delivered exactly once.
  final String? pendingCaptureText;

  final void Function(int index) goToTab;

  /// Switches to Слово and prefills the field. The seam a Share Sheet or a Siri
  /// shortcut will arrive through.
  final void Function(String prefill) captureText;

  final VoidCallback consumeCaptureText;

  @override
  bool get insideShell => true;

  static HomeShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeShellScope>();

  /// Throws outside the shell. Callers that may also live on a pushed route —
  /// which is most of them — want [maybeOf].
  static HomeShellScope of(BuildContext context) => maybeOf(context)!;

  @override
  bool updateShouldNotify(HomeShellScope oldWidget) =>
      oldWidget.selectedTab != selectedTab ||
      oldWidget.pendingCaptureText != pendingCaptureText;
}

// ---------------------------------------------------------------------------
// Placeholder tabs.
//
// Three of the four tab screens land in Wave 5 and each is ONE line in
// `_HomeShellState._tab` to swap: `_TodayTab` -> `ReviewHomeScreen` (T5.4),
// `_InboxTab` -> `InboxScreen` (T5.2), `_DictionaryTab` -> `DictionaryScreen`
// (T5.3). They are written against the REAL repositories rather than against
// stub data on purpose: a shell that only proves it can lay out four grey boxes
// proves nothing about the reactive spine every one of those screens depends on.
// ---------------------------------------------------------------------------

/// «Сегодня», until T5.4.
///
/// Missing, and deliberately not faked here: the mode selector, the archive
/// line and the «год назад» line.
class _TodayTab extends StatefulWidget {
  const _TodayTab();

  @override
  State<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<_TodayTab> {
  /// Built once, not per build: `watchOverview` owns a 60-second pulse timer,
  /// and re-creating the stream on every rebuild would leak one per rebuild.
  Stream<ReviewOverview>? _overview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _overview ??= AppScope.of(context).review.watchOverview();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.reviewTitle,
      gutter: false,
      child: PalabraAsync<ReviewOverview>(
        stream: _overview!,
        builder: (context, overview) {
          if (overview.isEmpty) {
            // Two different empty states, because they need two different
            // sentences: nothing due today is the good outcome, nothing active
            // at all is a missing step with one obvious next action.
            return overview.activeUnits == 0
                ? PalabraEmptyState(
                    title: l10n.reviewNothingActive,
                    actionLabel: l10n.reviewOpenInbox,
                    onAction: () =>
                        HomeShellScope.of(context).goToTab(HomeShell.inboxTab),
                  )
                : PalabraEmptyState(title: l10n.reviewNothingDueEver);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.lg,
              PalabraSpacing.gutter,
              PalabraSpacing.xxl,
            ),
            children: [
              Text(
                l10n.reviewDueLine(overview.sessionSize),
                style: PalabraTypography.gloss,
              ),
              const SizedBox(height: PalabraSpacing.xl),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: () => PalabraRoutes.reviewSession(context),
                  child: Text(l10n.actionStart),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// «Инбокс», until T5.2.
///
/// Missing, and deliberately not faked here: swipe gestures, multi-select, the
/// filter chips, the sort menu and the bulk-promote sheet. What it does carry is
/// the shape T5.2 keeps — an id list loaded once and hydrated in a window —
/// and one real promotion with a real undo, because that is the path the whole
/// reactive spine hangs off.
class _InboxTab extends StatefulWidget {
  const _InboxTab();

  @override
  State<_InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends State<_InboxTab> {
  /// T5.2 hydrates windows of 60 as the list scrolls. This preview is a fixed
  /// first page, because a placeholder that implemented paging would be a
  /// second implementation to throw away.
  static const _previewLimit = 50;

  PalabraServices? _services;
  StreamSubscription<InboxCounts>? _counts;
  List<InboxEntry> _entries = const [];
  int _total = 0;

  /// Discards the result of a reload that a newer one has overtaken.
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;

    unawaited(_counts?.cancel());
    // The count stream is the trigger, not just the header: it fires on every
    // write that could add or remove a row, which is what makes a promotion
    // take its row off this list without the screen tracking ids itself.
    _counts = services.triage.watchCounts().listen((counts) {
      if (!mounted) return;
      setState(() => _total = counts.total);
      unawaited(_reload());
    });
  }

  @override
  void dispose() {
    unawaited(_counts?.cancel());
    super.dispose();
  }

  Future<void> _reload() async {
    final services = _services;
    if (services == null) return;
    final token = ++_generation;

    final ids = await services.triage.inboxIds();
    final entries = await services.triage.hydrate(
      ids.take(_previewLimit).toList(),
    );
    if (!mounted || token != _generation) return;
    setState(() => _entries = entries);
  }

  Future<void> _promote(InboxEntry entry) async {
    final services = _services;
    if (services == null) return;
    final l10n = AppLocalizations.of(context);

    final action = await services.promotion.promote([entry.unitId]);
    if (!mounted) return;
    // Undo rather than a confirmation dialog: a modal per decision is friction
    // on a screen whose entire purpose is making hundreds of them, and undo is
    // strictly better because it costs nothing until it is needed.
    PalabraMessenger.undo(
      context,
      l10n.wordCardStatusActive,
      onUndo: () => unawaited(services.promotion.undo(action)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.inboxTitle,
      gutter: false,
      child: _entries.isEmpty
          ? PalabraEmptyState(
              title: l10n.inboxEmptyTitle,
              body: l10n.inboxEmptyBody,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
              itemCount: _entries.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PalabraSpacing.gutter,
                      PalabraSpacing.sm,
                      PalabraSpacing.gutter,
                      0,
                    ),
                    child: PalabraSectionLabel(l10n.inboxHeader(_total)),
                  );
                }

                final entry = _entries[index - 1];
                return ListTile(
                  title: SpanishText(
                    entry.headword,
                    size: SpanishTextSize.inline,
                  ),
                  // Raw glosses are up to 187 characters in the shipped bundle;
                  // shortening is the widget's job, not the repository's.
                  subtitle: Text(
                    GlossText.display(entry.gloss),
                    style: PalabraTypography.gloss,
                  ),
                  trailing: TextButton(
                    onPressed: () => _promote(entry),
                    child: Text(l10n.inboxPromoteSelected(1)),
                  ),
                  onTap: entry.lemmaId == null
                      ? null
                      : () => PalabraRoutes.wordCard(
                          context,
                          lemmaId: entry.lemmaId!,
                          highlightUnitId: entry.unitId,
                        ),
                );
              },
            ),
    );
  }
}

/// «Словарь», until T5.3.
///
/// Missing, and deliberately not faked here: the two segments, search, the
/// filter chips, the sort menu, paging and the gear into Settings. One read of
/// the first page, because [VocabularyRepository.browse] is a future rather than
/// a stream and a placeholder has no business inventing the invalidation policy
/// T5.3 will choose.
class _DictionaryTab extends StatefulWidget {
  const _DictionaryTab();

  @override
  State<_DictionaryTab> createState() => _DictionaryTabState();
}

class _DictionaryTabState extends State<_DictionaryTab> {
  PalabraServices? _services;
  List<VocabularyEntry> _entries = const [];
  int _words = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_load());
  }

  Future<void> _load() async {
    final services = _services;
    if (services == null) return;
    final words = await services.vocabulary.wordCount();
    final entries = await services.vocabulary.browse();
    if (!mounted) return;
    setState(() {
      _words = words;
      _entries = entries;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.dictionaryTitle,
      gutter: false,
      actions: [
        IconButton(
          tooltip: l10n.settingsTitle,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => PalabraRoutes.settings(context),
        ),
      ],
      child: _entries.isEmpty
          ? PalabraEmptyState(
              title: l10n.captureEmptyTitle,
              body: l10n.captureEmptyBody,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
              itemCount: _entries.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      PalabraSpacing.gutter,
                      PalabraSpacing.sm,
                      PalabraSpacing.gutter,
                      0,
                    ),
                    child: PalabraSectionLabel(
                      // ONE ROW PER LEMMA, so this is a count of words rather
                      // than of learning units: a promoted verb owns seven
                      // units and is one word.
                      l10n.dictionaryHeader(l10n.wordsCount(_words)),
                    ),
                  );
                }

                final entry = _entries[index - 1];
                return ListTile(
                  title: SpanishText(
                    entry.headword,
                    size: SpanishTextSize.inline,
                  ),
                  subtitle: Text(
                    GlossText.display(entry.glosses.join('; ')),
                    style: PalabraTypography.gloss,
                  ),
                  onTap: entry.lemmaId == null
                      ? null
                      : () => PalabraRoutes.wordCard(
                          context,
                          lemmaId: entry.lemmaId!,
                        ),
                );
              },
            ),
    );
  }
}
