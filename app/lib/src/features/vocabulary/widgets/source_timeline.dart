import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/db/app_database.dart';
import '../../../data/db/tables.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/spanish_text.dart';

/// Every time this word was met, newest first.
///
/// **This is the emotional-return surface, and with media capture cut it is the
/// only one.** Everything else on the word card is reference data the bundle
/// could have told anyone; this is the part that is only true of this user —
/// where they were, what was being said, when. It is the difference between an
/// archive of words you live with and a wordlist.
///
/// Which is why it is a timeline and not a count: «встречено 3 раза» collapses
/// three afternoons into a number, and the three afternoons are the point.
class SourceTimeline extends StatelessWidget {
  const SourceTimeline({
    required this.sources,
    required this.onAddEncounter,
    this.busy = false,
    super.key,
  });

  /// Newest first, across every unit of the lemma — the way
  /// `VocabularyRepository.wordCard` returns them. A verb's six presente units
  /// have no encounters of their own; every Source on the card came in on the
  /// sense the user actually caught.
  final List<Source> sources;

  /// «+ ещё одна встреча» — records a manual [SourceKind.manual] encounter.
  ///
  /// Meeting a word again is the normal case, not an edge case: capture already
  /// attaches a second Source rather than forking the unit, and this is the same
  /// act performed from the card instead of from the field.
  final VoidCallback onAddEncounter;

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Explicitly `d MMMM yyyy` rather than `yMMMMd`, which in Russian appends
    // «г.» — a legal-document flourish on a line that is meant to read like a
    // diary entry.
    final dateFormat = DateFormat('d MMMM yyyy', l10n.localeName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
          ),
          child: Text(_summary(l10n), style: PalabraTypography.label),
        ),
        for (final source in sources)
          _EncounterRow(source: source, dateFormat: dateFormat),
        Padding(
          padding: const EdgeInsets.only(
            left: PalabraSpacing.md,
            top: PalabraSpacing.xs,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : onAddEncounter,
              child: Text(l10n.wordCardAddEncounter),
            ),
          ),
        ),
      ],
    );
  }

  /// «встречено 3 раза · впервые 12 марта», or the empty statement.
  String _summary(AppLocalizations l10n) {
    if (sources.isEmpty) return l10n.wordCardNoSources;
    // Newest first, so the FIRST encounter is the last row. Read off the list
    // rather than re-sorted: a second ordering here is a second thing to keep
    // in step with the repository.
    final first = sources.last.capturedAt;
    return l10n.wordCardSourceMeta(
      l10n.timesMetCount(sources.length),
      DateTime.fromMillisecondsSinceEpoch(first),
    );
  }
}

/// One encounter: when, how, where, and what was being said.
class _EncounterRow extends StatelessWidget {
  const _EncounterRow({required this.source, required this.dateFormat});

  final Source source;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final place = source.placeName;
    final phrase = source.contextPhrase;
    final note = source.note;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.md,
        PalabraSpacing.gutter,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: l10n.wordCardSourceKind(source.kind.name),
            child: Icon(
              _icon(source.kind),
              size: 16,
              color: PalabraColors.muted,
            ),
          ),
          const SizedBox(width: PalabraSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    dateFormat.format(
                      DateTime.fromMillisecondsSinceEpoch(source.capturedAt),
                    ),
                    if (place != null && place.isNotEmpty) place,
                  ].join(' · '),
                  // Tabular figures so a column of dates does not jitter.
                  style: PalabraTypography.numeric.copyWith(
                    color: PalabraColors.muted,
                  ),
                ),
                if (phrase != null && phrase.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: PalabraSpacing.xs),
                    // Guillemets and italic serif: the context phrase is the
                    // Spanish the user actually heard, and it is also the best
                    // cloze material this app will ever have.
                    child: SpanishText(
                      '«$phrase»',
                      size: SpanishTextSize.inline,
                    ),
                  ),
                if (note != null && note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: PalabraSpacing.xs),
                    // `catalogLevel`'s note is a bare level code
                    // (`level_import_service.dart`: "the level code, verbatim:
                    // the UI formats, data states") — `B2` alone reads as
                    // noise next to a real context phrase, so this is the one
                    // kind that gets sentence-cased through
                    // `wordCardSourceCatalog` instead of appearing bare.
                    child: Text(
                      source.kind == SourceKind.catalogLevel
                          ? l10n.wordCardSourceCatalog(note)
                          : note,
                      style: PalabraTypography.label,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _icon(SourceKind kind) => switch (kind) {
    SourceKind.manual => Icons.edit_outlined,
    SourceKind.lesson => Icons.school_outlined,
    SourceKind.photo => Icons.photo_outlined,
    SourceKind.conversation => Icons.record_voice_over_outlined,
    SourceKind.chat => Icons.chat_bubble_outline,
    SourceKind.topic => Icons.label_outline,
    SourceKind.pdfImport => Icons.description_outlined,
    SourceKind.catalogLevel => Icons.stairs_outlined,
  };
}
