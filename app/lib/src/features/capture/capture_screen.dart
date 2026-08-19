import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/capture_repository.dart';
import '../../data/db/tables.dart';
import '../../data/triage_repository.dart';
import '../../domain/enrichment/enrichment_provider.dart';
import '../../domain/enrichment/local_dictionary_provider.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../shell/home_shell.dart';
// One import across features, for one shared display rule. `partOfSpeechLabel`
// is where this product decides that the placeholder tag `unknown` is not a
// part of speech; the bundle browser reaches for it the same way, and a second
// copy of that rule here is how three of the four surfaces that render the tag
// came to disagree in the first place.
import '../vocabulary/word_card_screen.dart' show partOfSpeechLabel;
import 'widgets/reverse_hits.dart';

/// The capture screen — the benchmark is that adding a word is faster than
/// opening Apple Notes and typing it there.
///
/// So: the field is the launch destination, lookup happens while typing, saving
/// is one tap on the meaning you meant, and a save leaves the field empty and
/// focused for the next word. Those four facts are the product's single best
/// demonstration and none of them may be traded for a feature.
///
/// Note which of them is NOT «the keyboard is up when the app opens». Being the
/// destination is what makes capture fast; opening the keyboard over a screen
/// the user has not looked at yet only makes it loud. See [_syncWithShell].
///
/// What the screen shows below the field is decided by the SCRIPT the user is
/// typing in, which is the one thing this design got wrong for a long time:
/// «дом» used to answer «НЕТ В СЛОВАРЕ» about a word the bundle has always
/// held, because a Cyrillic string was fed to an es→ru lookup. A mostly-Cyrillic
/// query now goes to [LocalDictionaryProvider.reverseLookup] and comes back as
/// [ReverseHits].
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  /// Short enough to feel instant, long enough not to query on every keystroke.
  static const _debounce = Duration(milliseconds: 180);

  /// A preview, not the Инбокс. The full queue, with its filters and its bulk
  /// actions, is one tap away on the next tab.
  static const _recentLimit = 25;

  final _queryController = TextEditingController();
  final _glossController = TextEditingController();
  final _contextController = TextEditingController();
  final _focus = FocusNode();

  PalabraServices? _services;

  /// Built once per service graph, never per build: a stream rebuilt on every
  /// frame would re-subscribe to Drift on every frame.
  Stream<_Recent>? _recent;

  Timer? _debounceTimer;

  /// Monotonic token per lookup. Two can be in flight at once — a 600-row
  /// reverse scan overtaken by a one-row headword hit — and delivering them in
  /// completion order would repaint the screen with the answer to a question the
  /// user has already moved on from.
  int _lookupToken = 0;

  /// The last completed lookup, or null for "the field is empty", which is what
  /// puts the recent list back on screen.
  _Found? _found;

  /// The word the two draft fields under the query — the translation and «где /
  /// от кого» — were written about.
  ///
  /// Held because those drafts used to outlive the word they belonged to. Type
  /// «chapuza», write «халтура», change your mind and look up «guiri» instead,
  /// and «guiri» was filed as «халтура»: silent, wrong data in the one screen
  /// whose whole job is to be trusted with a word the user cannot check yet.
  /// Null when nothing on screen has drafts — an empty field, or a Cyrillic
  /// query, which offers no draft fields at all.
  String? _draftSubject;

  bool _busy = false;

  /// Whether the capture tab was selected at the previous dependency change.
  /// See [_syncWithShell].
  bool _wasSelected = false;

  /// Whether [_syncWithShell] has not run yet — i.e. this is the launch frame.
  ///
  /// The edge into the capture tab is normally what takes focus, and on the
  /// first sync that edge is the app OPENING, which is the one time it is
  /// unwelcome: the keyboard covers half the screen before the user has
  /// decided whether they came here to catch a word, check «Сегодня» or read
  /// the archive. See [_syncWithShell].
  bool _firstSync = true;

  /// The Share-Sheet text already taken from the shell, so a rebuild does not
  /// deliver it twice.
  String? _handledPrefill;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final services = AppScope.of(context);
    if (!identical(services, _services)) {
      _services = services;
      _recent = _watchRecent(services);
    }

    _syncWithShell();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _queryController.dispose();
    _glossController.dispose();
    _contextController.dispose();
    _focus.dispose();
    super.dispose();
  }

  // --- shell handshake -------------------------------------------------------

  /// Focus and the Share-Sheet prefill, both owned by the shell.
  ///
  /// Focus is taken on the EDGE into this tab, only into an EMPTY field, and
  /// **never on the launch frame** ([_firstSync]). Each of the three clauses
  /// answers a different way of getting this wrong. Unconditional autofocus
  /// yanks the keyboard back up over a half-typed word every time the user
  /// glances at the Инбокс and returns, because the shell drops focus on every
  /// tab switch. Focusing a non-empty field does the same thing on the way back
  /// in. And focusing on launch opens the app behind a keyboard nobody asked
  /// for — the screen still IS the launch destination, and the field is still
  /// one tap away, which is the whole of what the capture benchmark needs.
  ///
  /// The three paths that DO focus are unaffected, and they are the ones where
  /// the user has already said what they want: a Share-Sheet prefill
  /// ([_acceptPrefill]), a finished save ([_reset]) and a tab return.
  void _syncWithShell() {
    final shell = HomeShellScope.maybeOf(context);
    // Outside the shell — a widget test, or any future pushed route — there is
    // nothing to be behind, so the screen is always the selected one.
    final selected = shell == null || shell.selectedTab == HomeShell.captureTab;
    final prefill = shell?.pendingCaptureText;

    if (prefill == null) {
      _handledPrefill = null;
    } else if (prefill != _handledPrefill) {
      _handledPrefill = prefill;
      _afterFrame(() => _acceptPrefill(shell!, prefill));
    }

    if (!_firstSync &&
        selected &&
        !_wasSelected &&
        _queryController.text.isEmpty) {
      _afterFrame(_focus.requestFocus);
    }
    _wasSelected = selected;
    _firstSync = false;
  }

  /// Takes the string a Share Sheet or a Siri shortcut handed the shell.
  void _acceptPrefill(HomeShellScope shell, String text) {
    shell.consumeCaptureText();
    _queryController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
    unawaited(_lookup(text));
  }

  /// Runs [action] after the current frame, never inside it.
  ///
  /// Both callers are illegal during a build: `consumeCaptureText` calls
  /// `setState` on the SHELL, and `requestFocus` marks the focus scope dirty.
  /// `didChangeDependencies` runs inside the parent's build pass, so neither can
  /// be called from it directly.
  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  // --- lookup ---------------------------------------------------------------

  void _onChanged(String value) {
    _debounceTimer?.cancel();
    if (value.trim().isEmpty) {
      // Nothing to debounce: an emptied field should show the archive on the
      // same frame the last character disappeared.
      unawaited(_lookup(''));
      return;
    }
    _debounceTimer = Timer(_debounce, () => unawaited(_lookup(value)));
  }

  Future<void> _lookup(String raw) async {
    final query = raw.trim();
    final token = ++_lookupToken;
    final services = _services ?? AppScope.of(context);

    if (query.isEmpty) {
      if (mounted) setState(() => _show(null));
      return;
    }

    final found = _isMostlyCyrillic(query)
        ? _Reverse(await _reverseLookup(services, query))
        : await _forwardLookup(services, query);

    if (!mounted || token != _lookupToken) return;
    setState(() => _show(found));
  }

  /// Puts [found] on screen, dropping any drafts that were about another word.
  ///
  /// Call inside `setState`. The translation and «где / от кого» fields are
  /// notes about ONE word, so they live exactly as long as it is on screen:
  /// changing the query to a different headword — or emptying the field — takes
  /// them with it. Re-running the same lookup (a reverse hit tapped back into
  /// the field, a re-submit) keeps them, because that is still the same word.
  void _show(_Found? found) {
    _found = found;

    final subject = switch (found) {
      _Hit(:final enrichment) => enrichment.text,
      _Miss(:final query) => query,
      // A Cyrillic query shows candidates, never draft fields.
      _ => null,
    };
    if (subject == _draftSubject) return;

    _draftSubject = subject;
    _glossController.clear();
    _contextController.clear();
  }

  Future<_Found> _forwardLookup(PalabraServices services, String query) async {
    // The learned language is a parameter, never a literal: the bundle states
    // which pair it holds, and a hard-coded 'es'/'ru' here is what would have to
    // be found and changed in six places the day a second bundle exists.
    final hit = await services.enrichment.lookup(
      query,
      lang: services.dictionary.lang,
      glossLang: services.dictionary.glossLang,
    );
    return hit == null ? _Miss(query) : _Hit(hit);
  }

  Future<List<ReverseHit>> _reverseLookup(
    PalabraServices services,
    String query,
  ) async {
    final provider = services.enrichment;
    // `PalabraServices.enrichment` is typed as the [EnrichmentProvider] seam,
    // which is deliberately one-directional: reverse lookup is a property of
    // having the whole bundle on disk, not of the seam a future remote provider
    // would implement. So it is asked for, not assumed.
    if (provider is! LocalDictionaryProvider) return const [];
    return provider.reverseLookup(query);
  }

  /// True when the user is typing Russian rather than Spanish.
  ///
  /// Counted rather than sniffed from the first character, because a Cyrillic
  /// keyboard still produces Latin digits and punctuation, and because a
  /// half-switched layout («дom») should follow the majority. Spelt in code
  /// points on purpose: a character-class regex would put Cyrillic literals in a
  /// feature file, which is exactly what the design-system test forbids.
  static bool _isMostlyCyrillic(String query) {
    var cyrillic = 0;
    var latin = 0;
    for (final rune in query.runes) {
      if (rune >= 0x0400 && rune <= 0x04FF) {
        cyrillic++;
      } else if ((rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A) ||
          // Latin-1 Supplement and Latin Extended-A: á é í ó ú ü ñ.
          (rune >= 0xC0 && rune <= 0x17F)) {
        latin++;
      }
    }
    return cyrillic > latin;
  }

  // --- recent preview -------------------------------------------------------

  /// The Инбокс as it stands, re-read whenever anything could have changed it.
  ///
  /// `watchCounts` is a single watched `COUNT(*)`, so it fires on every write
  /// that adds or removes a triage row — including this screen's own captures.
  /// The window is then hydrated the same way the Инбокс does it, because a
  /// watched three-way join over 2920 rows would re-deserialise the whole queue
  /// on the UI isolate every time one word is caught.
  ///
  /// It also carries the two numbers the body needs in order not to LIE when the
  /// queue is empty: how many words the archive holds, and how far into the
  /// bundle the seed import has got. Both are single aggregate reads on a stream
  /// that already does a query and a hydration per event.
  Stream<_Recent> _watchRecent(PalabraServices services) =>
      services.triage.watchCounts().asyncMap((counts) async {
        final ids = await services.triage.inboxIds();
        final entries = await services.triage.hydrate(
          ids.take(_recentLimit).toList(),
        );
        // Read live rather than from `initialSettings`: importing the rest of
        // the bundle happens while this screen is alive in the shell's
        // `IndexedStack`, and the boot-time value would keep offering words the
        // user already has.
        final settings = await services.settings.read();
        return _Recent(
          total: counts.total,
          entries: entries,
          archiveWords: await services.vocabulary.wordCount(),
          seedImportedRank: settings.seedImportedRank,
        );
      });

  // --- writes ---------------------------------------------------------------

  Future<void> _captureSense(
    LemmaEnrichment enrichment,
    SenseEnrichment sense,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final result = await services.capture.captureSense(
        enrichment: enrichment,
        sense: sense,
      );
      await _attachSource(services, result);
      if (!mounted) return;
      _announce(l10n, enrichment.text, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _reset();
  }

  /// Captures EVERY usable sense of the looked-up word, in one action.
  ///
  /// «Выберите то, что вы встретили» is the right question for a word met in
  /// the wild, and the wrong one for a word being taken on deliberately: asked
  /// for `hacer`, a user who wants the verb wants «делать» AND «создавать», and
  /// getting them meant looking the same word up three times and picking a
  /// different line each time. So the choice stays, and this stands beside it.
  ///
  /// One unit per sense, which is what [SenseEnrichment] already means to this
  /// app — «you learn meanings, not words». That has a consequence worth stating
  /// out loud: taking all of them makes `lemmaHasOtherSenseUnit` true for the
  /// lemma, which makes es→ru recognition ineligible for every one of those
  /// units, because shown `hacer` alone the user cannot know which meaning is
  /// being asked for. The words are still asked — as ru→es, typed and cloze —
  /// and that is the honest trade rather than a defect.
  ///
  /// Sequential rather than concurrent on purpose: each [CaptureRepository.captureSense]
  /// opens its own transaction and the first one copies the lemma the rest then
  /// find, so running them together would race on that copy.
  Future<void> _captureAllSenses(
    LemmaEnrichment enrichment,
    List<SenseEnrichment> senses,
  ) async {
    if (_busy || senses.isEmpty) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      var added = 0;
      for (final sense in senses) {
        final result = await services.capture.captureSense(
          enrichment: enrichment,
          sense: sense,
        );
        // A new encounter with the WORD, recorded once per unit — each sense is
        // its own unit and its own review history, so each needs its own source
        // row or the ones the user did not tap would have no provenance at all.
        await _attachSource(services, result);
        if (!result.wasAlreadyCaptured) added++;
      }
      if (!mounted) return;
      // The count is what is NEW. Saying «3 значения» about a word that already
      // had two of them is the screen overstating what it just did, and this
      // message is the only confirmation the user gets.
      PalabraMessenger.show(
        context,
        added == 0
            ? l10n.captureAlreadyThere(enrichment.text)
            : l10n.captureAddedAll(enrichment.text, l10n.sensesCount(added)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _reset();
  }

  /// Files a word the bundle has never heard of.
  ///
  /// **The translation is optional, and that is the point of the screen.** A
  /// user who hears «chapuza» on a building site is capturing it BECAUSE they
  /// do not know the Russian; this used to `return` on an empty gloss while
  /// «Сохранить в инбокс» stayed enabled, so the one capture the app exists for
  /// silently did nothing. An untranslated unit is filed, shown as
  /// [AppLocalizations.captureNeedsGloss] in the Инбокс, and — because
  /// `GlossText.isEmpty` makes it `UnitDefect.noUsableGloss` — skipped by
  /// `ExerciseEligibility` rather than graded, until triage fills the meaning
  /// in.
  Future<void> _captureManual(String word) async {
    // `word` comes from the query the lookup was run on, so it is empty only if
    // this were called with no query on screen — which no build path does.
    if (_busy || word.isEmpty) return;
    final gloss = _glossController.text.trim();
    setState(() => _busy = true);

    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final result = await services.capture.captureManual(
        word: word,
        gloss: gloss,
        language: services.dictionary.lang,
      );
      // `captureManual` stores the translation only when it CREATES the sense.
      // The word this screen invites you to file untranslated — «уточните его
      // потом» — already has one, so typing the meaning in on a second capture
      // used to be answered with «уже был» and thrown away. Applying it here is
      // what [_captureBundled] already does for the same reason.
      if (gloss.isNotEmpty) {
        await services.editing.editGloss(senseId: result.senseId, gloss: gloss);
      }
      await _attachSource(services, result);
      if (!mounted) return;
      _announce(l10n, word, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _reset();
  }

  /// Captures a word the bundle HAS, whose every sense ships unusable.
  ///
  /// Correction B4's path, and it must not be [_captureManual]: that files a
  /// second lemma under `partOfSpeech: 'unknown'` with `dataSource: user`,
  /// throwing away the gender, IPA, frequency rank and part of speech the
  /// bundle really holds and forking a word the user can then meet twice. So
  /// the bundle enrichment is captured as itself and the translation — if the
  /// user wrote one — is applied on top through `EditingRepository`, which is
  /// exactly what `BundleBrowseBody._add` does.
  Future<void> _captureBundled(LemmaEnrichment enrichment) async {
    if (_busy) return;
    final gloss = _glossController.text.trim();
    setState(() => _busy = true);

    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final result = await services.capture.captureSense(
        enrichment: enrichment,
        // Every lemma in the shipped bundle has at least one sense row; the
        // fallback is for the shape of the type, not for a case the data
        // produces.
        sense:
            enrichment.senses.firstOrNull ??
            const SenseEnrichment(
              gloss: '',
              orderIndex: 0,
              dataSource: DataSource.user,
            ),
      );
      // Only when there is something to write: `editGloss` rejects an empty
      // string, and capturing without a translation is legal here.
      if (gloss.isNotEmpty) {
        await services.editing.editGloss(senseId: result.senseId, gloss: gloss);
      }
      await _attachSource(services, result);
      if (!mounted) return;
      _announce(l10n, enrichment.text, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _reset();
  }

  /// Records the encounter, with «где / от кого» if the user gave one.
  ///
  /// A repeat capture is not a duplicate — it is another meeting with the same
  /// word — so it attaches a new [Source] to the existing unit rather than
  /// forking its review history. The context phrase is also the best cloze
  /// source the app has: `ClozeBuilder` prefers a sentence the user actually met
  /// over anything in the bundle.
  Future<void> _attachSource(PalabraServices services, CaptureResult result) {
    final where = _contextController.text.trim();
    return services.capture.addSource(
      learningUnitId: result.learningUnitId,
      kind: SourceKind.manual,
      contextPhrase: where.isEmpty ? null : where,
    );
  }

  /// One line, through the messenger that lifts it clear of the `NavigationBar`.
  ///
  /// No conjugation count to report any more: a verb's presente forms are
  /// created at PROMOTION, so capturing one adds exactly the sense the user
  /// picked. The old «+6 форм» suffix was true when it was written and would be
  /// a lie now.
  void _announce(AppLocalizations l10n, String word, CaptureResult result) {
    PalabraMessenger.show(
      context,
      result.wasAlreadyCaptured
          ? l10n.captureAlreadyThere(word)
          : l10n.captureAdded(word),
    );
  }

  /// Back to an empty, focused field — the state the screen exists to be in.
  void _reset() {
    _debounceTimer?.cancel();
    // A lookup still in flight must not repaint the field the user is about to
    // type their next word into.
    _lookupToken++;
    _queryController.clear();
    if (!mounted) return;
    // `_show(null)` is what clears the two draft fields, so they are cleared
    // here in exactly the same place and by exactly the same rule as when the
    // user retypes the query — one definition of "these notes are about that
    // word", not two.
    setState(() => _show(null));
    _focus.requestFocus();
  }

  /// Hands a reverse hit back to the field as a Spanish query.
  ///
  /// Not a capture: a [ReverseHit] knows one sense of one lemma, and saving
  /// straight from it would pick a meaning on the user's behalf. Round-tripping
  /// through the normal path asks the question this screen always asks.
  void _selectReverseHit(ReverseHit hit) {
    _debounceTimer?.cancel();
    _queryController.value = TextEditingValue(
      text: hit.word,
      selection: TextSelection.collapsed(offset: hit.word.length),
    );
    unawaited(_lookup(hit.word));
  }

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.appTitle,
      gutter: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildField(l10n),
          const Divider(),
          Expanded(child: _buildBody(l10n)),
        ],
      ),
    );
  }

  Widget _buildField(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.sm,
        PalabraSpacing.gutter,
        PalabraSpacing.xl,
      ),
      // Clamped for the same reason `SpanishText` clamps its display size: a
      // 30pt line already fills the width of a phone, and past ~1.8x the field
      // would push the list it sits above off the screen entirely.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.8,
        child: TextField(
          controller: _queryController,
          focusNode: _focus,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          // The field is a Spanish word being written, so it obeys the same
          // italic-serif rule as one that has been.
          style: PalabraTypography.spanishDisplay,
          decoration: InputDecoration(
            hintText: l10n.captureHint,
            hintStyle: PalabraTypography.spanishDisplay.copyWith(
              color: PalabraColors.muted,
            ),
          ),
          onChanged: _onChanged,
          onSubmitted: (value) => unawaited(_lookup(value)),
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    final found = _found;
    if (found == null) return _buildRecent(l10n);

    return switch (found) {
      _Hit(:final enrichment) => _buildHit(l10n, enrichment),
      _Reverse(:final hits) when hits.isNotEmpty => ReverseHits(
        hits: hits,
        onSelect: _selectReverseHit,
      ),
      // A Russian word the bundle does not answer for. Deliberately NO manual
      // field: the word in the box is Russian, and «сохранить» here would file a
      // Cyrillic string as a Spanish headword.
      _Reverse() => _scrollable(
        PalabraEmptyState(title: l10n.dictionaryNothingFound),
      ),
      _Miss(:final query) => _buildMiss(l10n, query),
    };
  }

  /// The body when nothing has been typed: the queue, or a sentence about why
  /// there is no queue.
  ///
  /// The empty branch is chosen on the ARCHIVE, not on the queue, and that
  /// distinction is the whole point. An empty Инбокс is the NORMAL resting state
  /// of a user who keeps up with their triage — it is what «Разобрать всё» on
  /// the first morning produces — and this screen used to answer it with «Тихий
  /// архив слов, с которыми вы живёте. Начните с любого», on the launch screen,
  /// to somebody holding five hundred words. Two different facts had been folded
  /// into one empty slot: "you have caught nothing yet" and "you have nothing
  /// left to sort".
  Widget _buildRecent(AppLocalizations l10n) {
    return PalabraAsync<_Recent>(
      stream: _recent!,
      // No `empty` slot: which sentence an empty queue deserves depends on data
      // only the builder has.
      builder: (context, recent) {
        if (recent.entries.isEmpty) {
          return _scrollable(
            recent.archiveWords == 0
                ? _buildEmpty(l10n, recent)
                : _buildTriaged(l10n, recent),
          );
        }

        return ListView.separated(
          keyboardDismissBehavior: _dismissKeyboard,
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.lg,
            PalabraSpacing.gutter,
            PalabraSpacing.xxl,
          ),
          itemCount: recent.entries.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: PalabraSpacing.lg),
          itemBuilder: (context, index) {
            if (index == 0) {
              return PalabraSectionLabel(l10n.inboxHeader(recent.total));
            }
            final entry = recent.entries[index - 1];
            return _RecentRow(
              entry: entry,
              onTap: entry.lemmaId == null
                  ? null
                  : () => unawaited(
                      PalabraRoutes.wordCard(
                        context,
                        lemmaId: entry.lemmaId!,
                        highlightUnitId: entry.unitId,
                      ),
                    ),
            );
          },
        );
      },
    );
  }

  /// Every other body on this screen is a `ListView`; these two are sentences.
  ///
  /// A sentence still has to scroll: at 3x text scale «Тихий архив слов…» is
  /// thirteen lines tall on a phone, and a `Column` that cannot scroll clips it
  /// — taking the one action on the page with it. It also has to scroll to be
  /// draggable at all, which is what [_dismissKeyboard] rides on; iOS bouncing
  /// physics accept a drag even when there is nothing to scroll.
  Widget _scrollable(Widget child) => SingleChildScrollView(
    keyboardDismissBehavior: _dismissKeyboard,
    child: child,
  );

  /// Drag anywhere on this screen's body and the keyboard goes away.
  ///
  /// This is the only thing that makes the rest of the app reachable. The field
  /// takes focus on arrival — that IS the product's launch promise — so the
  /// software keyboard is up from the first frame, and Flutter's `Scaffold`
  /// leaves `bottomNavigationBar` at the bottom of the screen, behind it.
  /// Measured on an iPhone 17 Pro: the keyboard covers everything below y=566
  /// and the tab bar lives at 810–874, so «Сегодня», «Инбокс» and «Словарь» are
  /// invisible and untappable from the launch screen. Nothing else in the app
  /// dismissed the keyboard: not tapping the page, not scrolling the list — so
  /// a first run that chose «Начну со своих слов» had NO way out of this screen
  /// at all, and every widget test passed because a test taps a `NavigationBar`
  /// the OS keyboard is only covering on a real device.
  ///
  /// `onDrag` rather than a tap-to-dismiss overlay: it is the gesture iOS itself
  /// uses in Messages and Mail, it costs no widget and no hit-test area, and it
  /// cannot fight the field for the taps that belong to it.
  static const _dismissKeyboard = ScrollViewKeyboardDismissBehavior.onDrag;

  /// How many bundle words the seed import has NOT taken yet.
  ///
  /// The same arithmetic the Инбокс's empty state uses, and it has to be the
  /// same: this screen offered «Ещё 2920 слов из учебника →» to a user who had
  /// already imported all 2920, which is the app inviting somebody to do a thing
  /// it has already done.
  ///
  /// `seed_lemmas`, NOT `lemmas`: since bundle v3, `lemmas` counts the whole
  /// CEFR catalog (9000), while the seed import only ever offers the frozen
  /// textbook prefix `seedImportedRank` is a high-water mark over.
  int _bundleRemaining(_Recent recent) {
    final words =
        int.tryParse(_services?.dictionary.meta['seed_lemmas'] ?? '') ?? 0;
    final remaining = words - recent.seedImportedRank;
    return remaining < 0 ? 0 : remaining;
  }

  /// Nothing caught, ever. The screen's own voice on an archive that is empty.
  Widget _buildEmpty(AppLocalizations l10n, _Recent recent) {
    // One line into the bundle browser, and nothing else. A grid of starter
    // chips was cut here (correction B5): four separate surfaces for "get more
    // words in" is three too many, and the browser is the permanent one.
    final remaining = _bundleRemaining(recent);

    return PalabraEmptyState(
      // The two sentences are one thought and read as one paragraph — this is
      // the screen's own voice on an empty archive, not a list's empty slot.
      title: '${l10n.captureEmptyTitle}\n${l10n.captureEmptyBody}',
      actionLabel: remaining > 0 ? l10n.captureBundleLink(remaining) : null,
      onAction: remaining > 0
          ? () => unawaited(PalabraRoutes.bundleBrowse(context))
          : null,
    );
  }

  /// The queue is empty and the archive is not: everything caught is sorted.
  ///
  /// The two Инбокс strings verbatim, because this list IS the Инбокс preview —
  /// its header is `inboxHeader` — and «Слова появятся здесь, когда вы их
  /// поймаете» is precisely what the field above this sentence is for. Saying it
  /// here rather than inventing a third sentence also keeps the two screens from
  /// drifting apart in the one state a user in good standing lives in.
  Widget _buildTriaged(AppLocalizations l10n, _Recent recent) {
    final remaining = _bundleRemaining(recent);

    return PalabraEmptyState(
      title: l10n.inboxEmptyTitle,
      body: l10n.inboxEmptyBody,
      actionLabel: remaining > 0 ? l10n.captureBundleLink(remaining) : null,
      onAction: remaining > 0
          ? () => unawaited(PalabraRoutes.bundleBrowse(context))
          : null,
    );
  }

  Widget _buildHit(AppLocalizations l10n, LemmaEnrichment result) {
    final matched = result.matchedForm;
    // 122 senses in the bundle carry a gloss with nothing usable in it. Judged
    // with `GlossText.isEmpty` rather than `gloss.isEmpty`: one of them is the
    // Wiktionary artifact `[[]]` and others are bare register labels.
    final senses = [
      for (final sense in result.senses)
        if (!GlossText.isEmpty(sense.gloss)) sense,
    ];

    return ListView(
      keyboardDismissBehavior: _dismissKeyboard,
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.lg,
        PalabraSpacing.gutter,
        PalabraSpacing.xxl,
      ),
      children: [
        if (matched != null) ...[
          // The user typed `hablo` and is being shown `hablar`; without this
          // line that is an unexplained different word.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: PalabraSpacing.xs,
            children: [
              SpanishText(matched.form, size: SpanishTextSize.inline),
              Text(
                l10n.captureMatchedForm(matched.pronoun, matched.tense),
                style: PalabraTypography.label,
              ),
            ],
          ),
          const SizedBox(height: PalabraSpacing.md),
        ],
        _Headword(text: result.text, ipa: result.ipa),
        const SizedBox(height: PalabraSpacing.xs),
        Text(_metaLine(l10n, result), style: PalabraTypography.label),
        const SizedBox(height: PalabraSpacing.xl),

        if (senses.isEmpty) ...[
          // Correction B4: every sense is unusable, so the manual path takes
          // over — while the headword, its IPA and its rank stay on screen,
          // because the WORD is in the bundle and only its translation is not.
          // Rendering an empty list here is the one thing that must not happen.
          PalabraSectionLabel(l10n.captureNoGloss),
          _buildManualFields(l10n, onSave: () => _captureBundled(result)),
        ] else ...[
          PalabraSectionLabel(l10n.captureChooseSense),
          for (final sense in senses)
            _SenseTile(
              sense: sense,
              enabled: !_busy,
              onTap: () => unawaited(_captureSense(result, sense)),
            ),
          // Only for a word that HAS several meanings: on a single-sense word
          // this button and the tile above it would do the same thing, and two
          // ways to perform one action is how a screen this small stops being
          // obvious.
          if (senses.length > 1) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              // Quiet, and below the list: the tile you tap is still the
              // primary answer to «что вы встретили».
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => unawaited(_captureAllSenses(result, senses)),
                child: Text(l10n.captureAddAllSenses(senses.length)),
              ),
            ),
          ],
          if (result.isVerb && result.conjugations.isNotEmpty) ...[
            const SizedBox(height: PalabraSpacing.lg),
            Text(l10n.captureVerbHint, style: PalabraTypography.label),
          ],
          const SizedBox(height: PalabraSpacing.xl),
          _buildContextField(l10n),
        ],
      ],
    );
  }

  Widget _buildMiss(AppLocalizations l10n, String query) {
    return ListView(
      keyboardDismissBehavior: _dismissKeyboard,
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.lg,
        PalabraSpacing.gutter,
        PalabraSpacing.xxl,
      ),
      children: [
        SpanishText(query, size: SpanishTextSize.display),
        const SizedBox(height: PalabraSpacing.xs),
        PalabraSectionLabel(l10n.captureNotInDictionary),
        _buildManualFields(l10n, onSave: () => _captureManual(query)),
      ],
    );
  }

  /// The write-your-own path: a translation, an optional «где / от кого», save.
  ///
  /// [onSave] rather than a word, because the two callers file the word in
  /// genuinely different ways — a bundle miss becomes a new user lemma, a
  /// bundle hit with no usable gloss keeps the bundle's own lemma — and the
  /// fields in between are the same fields.
  ///
  /// **Both are savable with the translation blank.** The line under the field
  /// says so: an empty field with no explanation reads as a required one, and
  /// the user who most needs this screen is the one who cannot fill it in yet.
  Widget _buildManualFields(
    AppLocalizations l10n, {
    required VoidCallback onSave,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _glossController,
          style: PalabraTypography.gloss,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: l10n.captureManualGlossHint,
            constraints: _fieldConstraints,
          ),
          onSubmitted: (_) => onSave(),
        ),
        const Divider(),
        const SizedBox(height: PalabraSpacing.xs),
        Text(l10n.captureGlossOptional, style: PalabraTypography.label),
        const SizedBox(height: PalabraSpacing.lg),
        _buildContextField(l10n),
        const SizedBox(height: PalabraSpacing.lg),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy ? null : onSave,
            child: Text(l10n.captureSaveToInbox),
          ),
        ),
      ],
    );
  }

  /// «где / от кого» — optional, one line, below the decision.
  ///
  /// Below rather than above because the fast path must stay one tap: this is
  /// the only thing keeping `Sources` non-empty now that media capture is cut,
  /// but a user catching a word on a bus is not filling it in, and a field
  /// between them and the meaning they meant would cost the two-second
  /// benchmark every time.
  Widget _buildContextField(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _contextController,
          style: PalabraTypography.gloss,
          textInputAction: TextInputAction.done,
          maxLines: 1,
          decoration: InputDecoration(
            hintText: l10n.captureContextHint,
            constraints: _fieldConstraints,
          ),
        ),
        const Divider(),
      ],
    );
  }

  /// The 44pt floor, applied to every field on this screen that is not the
  /// headword one.
  ///
  /// The app-wide `inputDecorationTheme` is `isDense` with 8pt of vertical
  /// padding, which renders a one-line field 39 logical pixels tall at text
  /// scale 1.0 — under `PalabraSpacing.minTapTarget`, and a real miss for a
  /// thumb even though it clears 44 at 2x and 3x. A minimum on the decorator
  /// rather than a fixed height: at large text scales the field must still be
  /// free to grow.
  static const _fieldConstraints = BoxConstraints(
    minHeight: PalabraSpacing.minTapTarget,
  );

  /// Part of speech · rank · provenance, in that order of usefulness.
  String _metaLine(AppLocalizations l10n, LemmaEnrichment result) {
    final rank = result.frequencyRank;
    return [
      // Free text, and legitimately multi-valued: `adj|noun`. Four bundle
      // lemmas — `conmigo`, `tomo`, `dorar` and `galleta` — carry the
      // PLACEHOLDER tag instead, which put the English word «unknown» under the
      // headword on the app's launch screen for a word as ordinary as
      // «galleta». `partOfSpeechLabel` is the one rule for that, shared with the
      // word card, the bundle browser, the Инбокс row and the review prompt.
      partOfSpeechLabel(result.partOfSpeech),
      if (rank != null) l10n.captureRankInTextbooks(rank),
      if (result.dataSource == DataSource.aiFilled) l10n.captureAiFilledMark,
      // Filtered after the fact, because dropping the placeholder can leave the
      // first element empty and a bare join would open the line with « · ».
    ].where((part) => part.isNotEmpty).join(' · ');
  }
}

// ---------------------------------------------------------------------------
// What one lookup found.
//
// Sealed rather than three nullable fields, because the four outcomes are
// genuinely exclusive and the compiler should be the thing that says so — the
// version with a `_result` and a `_looked` flag beside it could represent
// "missed AND hit", and did.
// ---------------------------------------------------------------------------

sealed class _Found {
  const _Found();
}

class _Hit extends _Found {
  const _Hit(this.enrichment);
  final LemmaEnrichment enrichment;
}

class _Reverse extends _Found {
  const _Reverse(this.hits);
  final List<ReverseHit> hits;
}

class _Miss extends _Found {
  const _Miss(this.query);

  /// The word to file if the user writes their own translation. Carried
  /// because by then the field may have been cleared and re-typed.
  final String query;
}

/// One frame of the Инбокс preview: the window that is rendered, and the true
/// size of the queue it is a window onto.
class _Recent {
  const _Recent({
    required this.total,
    required this.entries,
    required this.archiveWords,
    required this.seedImportedRank,
  });

  final int total;
  final List<InboxEntry> entries;

  /// Words in «Словарь», one row per lemma. What tells an archive nobody has
  /// started from an Инбокс somebody has finished.
  final int archiveWords;

  /// Highest bundle rank already imported, so the link into the bundle browser
  /// offers what is left rather than the whole file.
  final int seedImportedRank;
}

/// A headword and its pronunciation.
///
/// A `Wrap`, not the baseline-aligned `Row` this used to be: there only the word
/// was `Flexible`, so at large text scales the IPA ran straight off the right
/// edge. A Wrap cannot overflow — the IPA drops to its own line — and bottom
/// alignment reads as a baseline while both fit on one.
class _Headword extends StatelessWidget {
  const _Headword({required this.text, this.ipa});

  final String text;
  final String? ipa;

  @override
  Widget build(BuildContext context) {
    final ipa = this.ipa;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: PalabraSpacing.sm,
      runSpacing: PalabraSpacing.xs,
      children: [
        SpanishText(text, size: SpanishTextSize.display),
        if (ipa != null)
          Padding(
            // Nudged off the descender line so bottom alignment lands where a
            // baseline would. IPA renders in the sans by token: Literata is
            // missing 22 of the characters the bundle's transcriptions use.
            padding: const EdgeInsets.only(bottom: PalabraSpacing.xs),
            child: Text(ipa, style: PalabraTypography.ipa),
          ),
      ],
    );
  }
}

/// One meaning, and the whole of the capture gesture.
class _SenseTile extends StatelessWidget {
  const _SenseTile({
    required this.sense,
    required this.enabled,
    required this.onTap,
  });

  final SenseEnrichment sense;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: PalabraSpacing.minTapTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The RAW gloss, not `GlossText.display`: this is the one screen
              // where the user is choosing BETWEEN meanings, and a shortened
              // «делать, производить…» hides the very words that tell two senses
              // apart.
              Expanded(
                child: Text(sense.gloss, style: PalabraTypography.gloss),
              ),
              const SizedBox(width: PalabraSpacing.md),
              const Icon(Icons.add, size: 18, color: PalabraColors.terracotta),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the Инбокс preview.
///
/// Deliberately not a `ListTile`: this list lives inside the shell's
/// `IndexedStack` alongside the real Инбокс, and two screens' worth of
/// `ListTile`s in one tree makes every "how many rows are there" assertion in
/// the app ambiguous.
class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.entry, this.onTap});

  final InboxEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // A word can now be captured with no translation at all — that is the whole
    // point of the manual path — and such a unit is skipped by every graded
    // exercise (`UnitDefect.noUsableGloss`). So it says what it is waiting for
    // rather than rendering a blank line the user has no reason to look at.
    final needsGloss = GlossText.isEmpty(entry.gloss);

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: PalabraSpacing.minTapTarget,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SpanishText(entry.headword),
            const SizedBox(height: PalabraSpacing.xs),
            Text(
              needsGloss
                  ? l10n.captureNeedsGloss
                  : GlossText.display(entry.gloss),
              // The marker is a state, not a translation, so it is not set in
              // the gloss face.
              style: needsGloss
                  ? PalabraTypography.label
                  : PalabraTypography.gloss,
            ),
          ],
        ),
      ),
    );
  }
}
