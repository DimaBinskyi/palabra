import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/db/tables.dart';
import '../../data/vocabulary_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/time/clock.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import 'widgets/conjugation_grid.dart';
import 'widgets/sense_row.dart';
import 'widgets/source_timeline.dart';

/// The full record of one lemma — every sense, the paradigm, every encounter.
///
/// Reached from the Инбокс, from «Словарь» and from review feedback, which is
/// why [highlightUnitId] exists: the caller knows which of a word's seven units
/// it was talking about, and arriving at a six-sense verb with nothing marked
/// makes the user find it again.
///
/// The card is live. Every action on it writes through a repository and the
/// screen learns what happened from `watchWordCard`, not from the future the
/// button awaited — so a suspension performed here and a suspension performed
/// in a review session leave the card in exactly the same state.
class WordCardScreen extends StatefulWidget {
  const WordCardScreen({
    required this.lemmaId,
    this.highlightUnitId,
    super.key,
  });

  final String lemmaId;

  /// The unit the caller came from. Marked, not scrolled to: a card is at most
  /// a couple of screens long, and an automatic scroll on arrival takes the
  /// header — the word itself — off screen before it has been read.
  final String? highlightUnitId;

  @override
  State<WordCardScreen> createState() => _WordCardScreenState();
}

class _WordCardScreenState extends State<WordCardScreen> {
  PalabraServices? _services;

  /// One card in a list, never a nullable card.
  ///
  /// `StreamBuilder.hasData` is `data != null`, so a `Stream<WordCard?>` that
  /// emits null is indistinguishable from a stream that has not emitted at all
  /// — the screen would show the loading skeleton forever for a word that has
  /// been removed. An empty list says "loaded, and there is nothing", which is
  /// exactly what `PalabraAsync.empty` is for.
  Stream<List<WordCard>>? _card;

  /// Resolved once. Hiding the speaker is the whole point: a phone with no
  /// Spanish voice must show no button, not a button that does nothing.
  Future<bool>? _speechAvailable;

  /// Start of today's review day, for «следующее повторение через N дней».
  int _dayStartMs = 0;

  /// `AppSettings.autoConjugationOnPromote`, read live rather than from the
  /// boot snapshot, because Settings can change it while this screen is open.
  bool _autoConjugation = true;

  /// The per-verb override, before any presente unit exists to read it off.
  bool? _conjugationOverride;

  /// A write is in flight. Every action is disabled until it lands, because two
  /// promotions of the same sense would race `ensureUnitForSense`.
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;

    _card = services.vocabulary
        .watchWordCard(widget.lemmaId)
        .map((card) => card == null ? const <WordCard>[] : [card]);
    _speechAvailable = services.tts.isAvailable;
    _dayStartMs = ReviewDay.today(
      services.clock,
      cutoffHour: services.initialSettings.dayCutoffHour,
    ).startMs;

    unawaited(_readSettings(services));
  }

  Future<void> _readSettings(PalabraServices services) async {
    final settings = await services.settings.read();
    if (!mounted) return;
    setState(() => _autoConjugation = settings.autoConjugationOnPromote);
  }

  @override
  void dispose() {
    // A tap-to-hear that outlives the screen would keep talking over whatever
    // the user opened next.
    unawaited(_services?.tts.stop() ?? Future<void>.value());
    super.dispose();
  }

  // --- writes ---------------------------------------------------------------

  /// Runs one write with the busy guard and the one error path this screen has.
  ///
  /// Nothing here may throw out of a tap handler: the failures that are actually
  /// reachable (a sense deleted from another screen between build and tap, a
  /// disk error) all leave the card perfectly renderable, and there is no crash
  /// reporting in this product to carry an uncaught exception off the device.
  Future<void> _write(Future<void> Function(PalabraServices) work) async {
    final services = _services;
    if (services == null || _busy) return;
    setState(() => _busy = true);
    try {
      await work(services);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'word card');
      if (mounted) {
        PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// «Учить это значение» — the ONLY per-sense promotion in the app.
  ///
  /// Two steps, because the second and third meanings of a captured lemma have
  /// no learning unit at all: `ensureUnitForSense` makes an Inbox unit, and
  /// `PromotionService` is what turns it active, reserves its introduction slot
  /// and runs the conjugation cascade.
  Future<void> _promoteSense(WordCard card, SenseCard sense) => _write((
    services,
  ) async {
    final unit = sense.unit;
    final unitId =
        unit?.id ?? await services.capture.ensureUnitForSense(sense.sense.id);
    final action = await services.promotion.promote([
      unitId,
    ], withConjugations: card.isVerb ? _learnPresente(card) : false);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    PalabraMessenger.undo(
      context,
      l10n.wordCardStatusActive,
      onUndo: () => unawaited(services.promotion.undo(action)),
    );
  });

  Future<void> _resumeSense(WordCard card, SenseCard sense) =>
      _write((services) async {
        final unit = sense.unit;
        if (unit == null) return;
        final action = await services.promotion.resume([
          unit.id,
        ], withConjugations: card.isVerb ? _learnPresente(card) : false);
        if (!mounted) return;
        PalabraMessenger.undo(
          context,
          AppLocalizations.of(context).wordCardStatusActive,
          onUndo: () => unawaited(services.promotion.undo(action)),
        );
      });

  Future<void> _suspendUnits(List<String> unitIds, String word) =>
      _write((services) async {
        if (unitIds.isEmpty) return;
        final action = await services.promotion.suspend(unitIds);
        if (!mounted) return;
        PalabraMessenger.undo(
          context,
          AppLocalizations.of(context).wordCardPostponed(word),
          onUndo: () => unawaited(services.promotion.undo(action)),
        );
      });

  /// «Убрать» — a soft delete of every live unit, undoable from the snackbar.
  ///
  /// The reference rows stay: the lemma, its senses and its examples are what
  /// the bundle copied in, and deleting them would make re-capturing the word
  /// fork its history instead of reviving it. What leaves is the user's
  /// commitment to learn it, which is what «Словарь» actually lists.
  Future<void> _removeWord(WordCard card) => _write((services) async {
    final unitIds = _liveUnitIds(card);
    if (unitIds.isEmpty) return;
    final action = await services.promotion.dismiss(unitIds);
    if (!mounted) return;
    PalabraMessenger.undo(
      context,
      AppLocalizations.of(context).wordCardRemoved(card.lemma.word),
      onUndo: () => unawaited(services.promotion.undo(action)),
    );
  });

  Future<void> _editGloss(SenseCard sense) async {
    final l10n = AppLocalizations.of(context);
    final text = await showGlossPrompt(
      context,
      title: l10n.wordCardEditGloss,
      initialValue: sense.sense.gloss,
    );
    if (text == null || !mounted) return;
    // Straight through `EditingRepository`: it is the only writer that flips
    // `dataSource` to `user`, and it is what preserves `originalGloss` the
    // first time — the reading «вернуть исходное» restores and the one place
    // the dictionary's wording still exists once this row is overwritten.
    await _write(
      (services) =>
          services.editing.editGloss(senseId: sense.sense.id, gloss: text),
    );
  }

  Future<void> _addSense(WordCard card) async {
    final l10n = AppLocalizations.of(context);
    final text = await showGlossPrompt(context, title: l10n.wordCardAddSense);
    if (text == null || !mounted) return;
    await _write(
      (services) =>
          services.editing.addUserSense(lemmaId: card.lemma.id, gloss: text),
    );
  }

  Future<void> _addEncounter(WordCard card) => _write((services) async {
    final unitIds = _liveUnitIds(card);
    if (unitIds.isEmpty) return;
    // Attached to the sense unit rather than to a conjugation form: a meeting
    // is a meeting with the word, and hanging it off `hablamos` would hide it
    // from the timeline of `hablar`.
    await services.capture.addSource(
      learningUnitId: unitIds.first,
      kind: SourceKind.manual,
    );
    if (!mounted) return;
    PalabraMessenger.show(
      context,
      AppLocalizations.of(context).wordCardEncounterAdded,
    );
  });

  /// The per-verb «учить формы presente» switch.
  ///
  /// Its state is read off the DATA — do live units exist for the forms —
  /// rather than stored, so it can never disagree with the grid underneath it.
  /// Before any of them exist there is nothing to read, and the override stands
  /// in until the next promotion consumes it.
  bool _learnPresente(WordCard card) =>
      card.forms.any((form) => form.unit != null) ||
      (_conjugationOverride ?? _autoConjugation);

  Future<void> _setLearnPresente(WordCard card, {required bool value}) async {
    final existing = [
      for (final form in card.forms)
        if (form.unit case final unit?) unit.id,
    ];

    // Nothing to create or remove yet: remember the answer for the promotion
    // that will ask for it.
    final anyActive = card.senses.any(
      (sense) => sense.unit?.status == UnitStatus.active,
    );
    if (existing.isEmpty && !(value && anyActive)) {
      setState(() => _conjugationOverride = value);
      return;
    }

    if (!value) {
      setState(() => _conjugationOverride = false);
      await _suspendOrRemoveForms(existing);
      return;
    }

    setState(() => _conjugationOverride = true);
    await _write((services) async {
      final settings = await services.settings.read();
      final slots = await services.introductionScheduler.reserve(
        card.forms.length,
        dailyLimit: settings.dailyNewUnitLimit,
        cutoffHour: settings.dayCutoffHour,
      );

      // The LAST reserved slot, and never before the meaning the forms are
      // forms OF — the same two rules `PromotionService` applies to the
      // cascade, because `hablo` gives the meaning of `hablar` away.
      final reserved = slots.isEmpty ? services.clock.nowMs() : slots.last;
      final parentDue = [
        for (final sense in card.senses)
          if (sense.unit?.status == UnitStatus.active)
            sense.unit?.dueAt ?? services.clock.nowMs(),
      ];
      final after = parentDue.isEmpty
          ? reserved
          : parentDue.reduce(math.max) + Duration.millisecondsPerDay;

      await services.capture.createConjugationUnits(
        card.lemma.id,
        dueAt: math.max(reserved, after),
      );
    });
  }

  Future<void> _suspendOrRemoveForms(List<String> unitIds) => _write((
    services,
  ) async {
    // Removed rather than suspended: a suspended form would still be the
    // user's, would still show in «Отложенные», and turning the switch back on
    // is what a user means by undoing this — which `createConjugationUnits`
    // does by reviving the soft-deleted rows in place, history intact.
    final action = await services.promotion.dismiss(unitIds);
    if (!mounted) return;
    PalabraMessenger.undo(
      context,
      AppLocalizations.of(context).wordCardLearnPresente,
      onUndo: () => unawaited(services.promotion.undo(action)),
    );
  });

  static List<String> _liveUnitIds(WordCard card) => [
    for (final sense in card.senses)
      if (sense.unit case final unit?) unit.id,
    for (final form in card.forms)
      if (form.unit case final unit?) unit.id,
  ];

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      // No title: the headword is the first thing in the body at display size,
      // and repeating it in the app bar would put the same word on screen twice
      // in two different sizes. The bar exists for the back button.
      leading: const BackButton(),
      gutter: false,
      child: PalabraAsync<List<WordCard>>(
        stream: _card!,
        empty: PalabraEmptyState(title: l10n.wordCardNotFound),
        builder: (context, cards) => _body(context, cards.single),
      ),
    );
  }

  Widget _body(BuildContext context, WordCard card) {
    final l10n = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
      children: [
        _Header(
          card: card,
          speechAvailable: _speechAvailable,
          onSpeak: () => unawaited(_services!.tts.speak(card.lemma.word)),
        ),
        const SizedBox(height: PalabraSpacing.xl),

        _sectionLabel(l10n.wordCardSectionSenses),
        for (final sense in card.senses)
          SenseRow(
            sense: sense,
            dayStartMs: _dayStartMs,
            busy: _busy,
            highlighted:
                widget.highlightUnitId != null &&
                sense.unit?.id == widget.highlightUnitId,
            onPromote: () => unawaited(_promoteSense(card, sense)),
            onResume: () => unawaited(_resumeSense(card, sense)),
            onSuspend: () =>
                unawaited(_suspendUnits([?sense.unit?.id], card.lemma.word)),
            onEdit: () => unawaited(_editGloss(sense)),
            onRevert: () => unawaited(
              _write(
                (services) => services.editing.revertGloss(sense.sense.id),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(left: PalabraSpacing.md),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : () => unawaited(_addSense(card)),
              child: Text(l10n.wordCardAddSense),
            ),
          ),
        ),

        if (card.forms.isNotEmpty) ...[
          const SizedBox(height: PalabraSpacing.xl),
          _sectionLabel(l10n.wordCardSectionPresente),
          SwitchListTile(
            value: _learnPresente(card),
            onChanged: _busy
                ? null
                : (value) => unawaited(_setLearnPresente(card, value: value)),
            title: Text(
              l10n.wordCardLearnPresente,
              style: PalabraTypography.gloss,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: PalabraSpacing.gutter,
            ),
          ),
          ConjugationGrid(
            forms: card.forms,
            highlightUnitId: widget.highlightUnitId,
          ),
        ],

        const SizedBox(height: PalabraSpacing.xl),
        _sectionLabel(l10n.wordCardSectionSources),
        SourceTimeline(
          sources: card.sources,
          busy: _busy || _liveUnitIds(card).isEmpty,
          onAddEncounter: () => unawaited(_addEncounter(card)),
        ),

        const SizedBox(height: PalabraSpacing.xl),
        _actions(context, card),

        if (card.hasOpenDataContent)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.xl,
              PalabraSpacing.gutter,
              0,
            ),
            // Rendered only when something on this card actually came from
            // Wiktionary. A blanket notice on every word would claim provenance
            // for the user's own translations, which is over-claiming in the
            // one place the licence makes it matter.
            child: Text(
              l10n.wordCardOpenDataNote,
              style: PalabraTypography.label,
            ),
          ),
      ],
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PalabraSpacing.gutter,
      0,
      PalabraSpacing.gutter,
      0,
    ),
    child: PalabraSectionLabel(text),
  );

  Widget _actions(BuildContext context, WordCard card) {
    final l10n = AppLocalizations.of(context);
    final scheduled = [
      for (final sense in card.senses)
        if (sense.unit?.status == UnitStatus.active) sense.unit!.id,
      for (final form in card.forms)
        if (form.unit?.status == UnitStatus.active) form.unit!.id,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.md),
      // A Wrap, not a Row: three Russian labels at 3x text scale are wider than
      // any phone, and an overflowing action bar is how a destructive action
      // ends up half off screen.
      child: Wrap(
        spacing: PalabraSpacing.sm,
        children: [
          if (scheduled.isNotEmpty) ...[
            TextButton(
              onPressed: _busy
                  ? null
                  : () => unawaited(PalabraRoutes.reviewSession(context)),
              child: Text(l10n.wordCardReviewNow),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => unawaited(_suspendUnits(scheduled, card.lemma.word)),
              child: Text(l10n.wordCardPostpone),
            ),
          ],
          if (_liveUnitIds(card).isNotEmpty)
            TextButton(
              onPressed: _busy ? null : () => unawaited(_removeWord(card)),
              child: Text(l10n.wordCardRemove),
            ),
        ],
      ),
    );
  }
}

/// Headword, pronunciation and provenance.
class _Header extends StatelessWidget {
  const _Header({
    required this.card,
    required this.speechAvailable,
    required this.onSpeak,
  });

  final WordCard card;
  final Future<bool>? speechAvailable;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lemma = card.lemma;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SpanishText(lemma.word, size: SpanishTextSize.display),
              ),
              FutureBuilder<bool>(
                future: speechAvailable,
                builder: (context, snapshot) {
                  // Absent, not disabled. A speaker that does nothing is worse
                  // than no speaker: the user taps it twice, turns the volume
                  // up and concludes the app is broken.
                  if (snapshot.data != true) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: l10n.wordCardSpeak,
                    icon: const Icon(Icons.volume_up_outlined),
                    onPressed: onSpeak,
                  );
                },
              ),
            ],
          ),
          if (lemma.ipa case final ipa?)
            // Inter, never the serif: of the 1438 lemmas that carry IPA,
            // Literata is missing 22 of the characters they use, so 37% of
            // these strings would render as tofu. See PalabraTypography.ipa.
            Text(ipa, style: PalabraTypography.ipa),
          // Nothing at all when there is nothing to say. A word the user caught
          // themselves has no part of speech, no gender and no rank, and an
          // empty `Text` there is a blank line the eye still stops on.
          if (_meta(l10n) case final meta when meta.isNotEmpty) ...[
            const SizedBox(height: PalabraSpacing.xs),
            Text(meta, style: PalabraTypography.label),
          ],
        ],
      ),
    );
  }

  String _meta(AppLocalizations l10n) {
    final lemma = card.lemma;
    return [
      partOfSpeechLabel(lemma.partOfSpeech),
      if (lemma.gender case final gender?) l10n.wordCardGender(gender),
      if (lemma.frequencyRank case final rank?) l10n.wordCardRank(rank),
      if (lemma.dataSource == DataSource.aiFilled) l10n.wordCardAiFilledMarker,
    ].where((part) => part.isNotEmpty).join('   ');
  }
}

/// The part of speech `CaptureRepository.captureManual` files a word the bundle
/// has never heard of under — and the tag four bundle lemmas carry themselves.
///
/// A placeholder, not a fact about the word, and an English one: rendered raw it
/// put «unknown» on the card of every word the user caught themselves, in a
/// Russian UI. `InboxRow` already drops it; the word card and the bundle browser
/// were the two surfaces that still showed it.
const partOfSpeechPlaceholder = 'unknown';

/// `adj|noun` -> «adj · noun», with [partOfSpeechPlaceholder] dropped.
///
/// Part of speech is Wiktionary's own open-ended tagging rather than an enum, so
/// the real tags are passed through as they are — but a tag that means "we do
/// not know" is not one of them, and printing it states a fact the app does not
/// have. Filtered per tag rather than on the whole string, because the tagging
/// is pipe-delimited and a future `noun|unknown` must lose only the half that
/// says nothing.
///
/// Dropped at DISPLAY rather than at capture: the string is half of the
/// `(language, text, part_of_speech)` dedupe key that the bundle, the `lemmas`
/// unique index and `DismissedLemmas` all share, and changing it at the source
/// would fork every word already stored.
String partOfSpeechLabel(String partOfSpeech) => partOfSpeech
    .split('|')
    .where((tag) => tag.isNotEmpty && tag != partOfSpeechPlaceholder)
    .join(' · ');

/// Asks for one line of Russian, and returns it trimmed, or null.
///
/// Shared with the bundle browser, where 121 lemmas ship with no usable gloss
/// at all and the row falls through to exactly this prompt (correction B4). A
/// dialog rather than an inline field because both call sites are list rows:
/// growing a row into an editor moves everything under it, and on the browser
/// that is a list the user is scrolling.
Future<String?> showGlossPrompt(
  BuildContext context, {
  required String title,
  String? initialValue,
  String? spanishWord,
}) => showDialog<String>(
  context: context,
  builder: (context) => _GlossDialog(
    title: title,
    initialValue: initialValue,
    spanishWord: spanishWord,
  ),
);

/// The prompt itself.
///
/// A `StatefulWidget` for one reason, and it is not style: the controller has to
/// live exactly as long as the ROUTE. Created beside `showDialog` and disposed
/// when its future completes, it is torn down while the dialog is still building
/// its exit transition — «A TextEditingController was used after being
/// disposed», on a screen whose whole job at that moment is saving the user's
/// text.
class _GlossDialog extends StatefulWidget {
  const _GlossDialog({
    required this.title,
    required this.initialValue,
    required this.spanishWord,
  });

  final String title;
  final String? initialValue;

  /// When present it takes the title, and [title] becomes the line under it:
  /// the italic-serif rule has no exceptions, and a Spanish headword set in the
  /// Russian face would be the only place in the product that broke it.
  final String? spanishWord;

  @override
  State<_GlossDialog> createState() => _GlossDialogState();
}

class _GlossDialogState extends State<_GlossDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// An empty translation is not a translation: `EditingRepository` throws on
  /// one, and a unit with no gloss is a card no exercise can ask about — the app
  /// already has 121 of those it did not choose.
  void _submit() {
    final value = _controller.text.trim();
    Navigator.of(context).pop(value.isEmpty ? null : value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final spanishWord = widget.spanishWord;

    return AlertDialog(
      title: spanishWord == null
          ? Text(widget.title, style: PalabraTypography.gloss)
          : SpanishText(spanishWord, size: SpanishTextSize.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (spanishWord != null) ...[
            Text(widget.title, style: PalabraTypography.label),
            const SizedBox(height: PalabraSpacing.sm),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            style: PalabraTypography.gloss,
            // Bounded on purpose. `maxLines: null` asks a dialog — which sizes
            // its content by intrinsic height — for an unbounded box, and the
            // field grows past the bottom of the screen. Three lines clears the
            // longest gloss in the bundle at 187 characters.
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(hintText: l10n.captureManualGlossHint),
            onSubmitted: (_) => _submit(),
          ),
          const Divider(),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        TextButton(onPressed: _submit, child: Text(l10n.actionSave)),
      ],
    );
  }
}
