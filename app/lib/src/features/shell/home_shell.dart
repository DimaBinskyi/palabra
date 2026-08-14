import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/triage_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../ui/palabra_messenger.dart';
import '../capture/capture_screen.dart';
import '../inbox/inbox_screen.dart';
import '../review/review_home_screen.dart';
import '../vocabulary/dictionary_screen.dart';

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

    // The true total is kept here and bounded where it is DRAWN
    // (`_NavBadge.maxCount`), so the number the shell holds stays the number the
    // Инбокс really contains and only the pill is capped.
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
      HomeShell.reviewTab => const ReviewHomeScreen(),
      HomeShell.inboxTab => const InboxScreen(),
      _ => const DictionaryScreen(),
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
///
/// The Инбокс badge has no such natural bound: importing «Все 2920» on day one
/// puts 2799 rows behind it. Anything past [maxCount] therefore reads «99+»
/// rather than a four-digit number that only grows, because the badge answers
/// «есть ли что разобрать», and no bigger number changes what the user does
/// next. A permanent «2799» is a backlog counter, and a backlog counter is the
/// same guilt mechanic as the overdue count this app refuses to compute.
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count, required this.child});

  /// Two digits, so the pill stays a pill at 3x text and the number stays
  /// something a person can read at a glance rather than parse.
  static const maxCount = 99;

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge.count(
    count: count,
    maxCount: maxCount,
    isLabelVisible: count > 0,
    child: child,
  );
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
