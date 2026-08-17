/// The predicates every query in the app is built from.
///
/// **This is the only file in which `deleted_at IS NULL` is written.** A soft
/// delete that one query forgets is worse than no soft delete at all: the row
/// comes back in exactly one screen, the user re-deletes it, and it comes back
/// again. Composing [alive] into every predicate here means a query either uses
/// one of these helpers and is correct, or is visibly hand-rolled in review.
///
/// Everything returns a composable `Expression<bool>`, so callers combine them
/// with `&` and `|` rather than reaching for raw SQL:
///
/// ```dart
/// select(learningUnits)..where((u) => inDictionary(u) & isLeech(u, 6));
/// ```
library;

import 'package:drift/drift.dart';

import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';

/// Milliseconds in a nominal day.
///
/// For arithmetic on *intervals* only. Never add this to a timestamp to get
/// "tomorrow": across a DST change a day is 23 or 25 hours, and the drift
/// compounds silently. Calendar days come from [ReviewDay].
const int kMsPerDay = 24 * 60 * 60 * 1000;

/// `deleted_at IS NULL` — the row still exists as far as the user is concerned.
///
/// Takes any table built on [SyncReadyTable]; pass the generated table instance
/// (`db.learningUnits`), never the declaration class.
Expression<bool> alive(SyncReadyTable table) => table.deletedAt.isNull();

/// Captured, not yet triaged. Never scheduled, never reviewed.
Expression<bool> inInbox($LearningUnitsTable u) =>
    alive(u) & u.status.equalsValue(UnitStatus.inbox);

/// Promoted to «Словарь» and therefore schedulable.
///
/// The status guard is not cosmetic: a unit can be suspended from the word card
/// while a review session still holds it in memory, and writing FSRS state to a
/// suspended unit is how a paused word silently resumes.
Expression<bool> inDictionary($LearningUnitsTable u) =>
    alive(u) & u.status.equalsValue(UnitStatus.active);

/// Paused by the user: kept, findable, not scheduled.
Expression<bool> isSuspended($LearningUnitsTable u) =>
    alive(u) & u.status.equalsValue(UnitStatus.suspended);

/// A unit whose content is a MEANING — a sense or a phrase, never an inflected
/// form.
///
/// This is what the ordinary review mix asks about, and the exclusion is a
/// product decision rather than an optimisation: shown `tener`, the user should
/// answer «иметь», not `tengo`. Conjugation lives in its own mode, chosen
/// deliberately, with its own tense picker — so a form must not reach the mix
/// even when it is due, and `due_at` on a conjugation unit means «when the
/// conjugation mode should ask again», not «put this in tomorrow's session».
///
/// Tested on the FK rather than on `kind` because the FK is what the partial
/// unique index and the three `CHECK`s are built on: `kind` and the FKs are
/// guaranteed consistent, and the FK is the indexed one.
Expression<bool> isMeaningUnit($LearningUnitsTable u) =>
    u.conjugationFormId.isNull();

/// The complement of [isMeaningUnit]: one inflected form of a verb.
Expression<bool> isConjugationUnit($LearningUnitsTable u) =>
    u.conjugationFormId.isNotNull();

/// Active units whose `due_at` has arrived by [atMs].
///
/// One column, two readings, and the caller picks which by what it passes:
/// `clock.nowMs() + learn-ahead` for `learning`/`relearning`, where minutes
/// genuinely mean minutes, and `ReviewDay.today(clock).endMs` for
/// `fresh`/`review`, which are due by day. Rows with a null `due_at` are
/// excluded by SQL's own null semantics — a comparison against NULL is NULL, not
/// true — which is what keeps Inbox rows out of every queue.
Expression<bool> dueBy($LearningUnitsTable u, int atMs) =>
    inDictionary(u) & u.dueAt.isSmallerOrEqualValue(atMs);

/// Units that have never been reviewed and are queued to be introduced by
/// [throughMs].
///
/// For `fresh` units `due_at` is a queue position rather than a schedule (see
/// [LearningUnits.dueAt]), so this is "how far down the introduction queue we
/// have reached", not "overdue".
Expression<bool> freshQueued($LearningUnitsTable u, int throughMs) =>
    inDictionary(u) &
    u.fsrsState.equalsValue(FsrsState.fresh) &
    u.dueAt.isSmallerOrEqualValue(throughMs);

/// Units worth offering to the user as leeches right now.
///
/// [minLapses] is `AppSettings.leechThreshold`. The second half is the anti-nag
/// refractory: once a suggestion has been dismissed, `leech_flagged_at_lapses`
/// holds the lapse count at that moment and the unit stays quiet until it has
/// failed four more times. Without it the same word is offered every session,
/// which is nagging, and the user stops reading the suggestion at all.
Expression<bool> isLeech($LearningUnitsTable u, int minLapses) =>
    alive(u) &
    u.lapses.isBiggerOrEqualValue(minLapses) &
    (u.leechFlaggedAtLapses.isNull() |
        u.lapses.isBiggerOrEqual(u.leechFlaggedAtLapses + const Constant(4)));

/// Whether the bundle lemma [lemmaKey] has been dismissed with «я это уже знаю».
///
/// Keyed by string because the dismissed row lives in the read-only bundle and
/// was never copied here, so there is no foreign key to join on. Build the key
/// with [lemmaKeyOf].
Expression<bool> isDismissed($DismissedLemmasTable d, String lemmaKey) =>
    d.lemmaKey.equals(lemmaKey);

/// The dedupe key shared by the bundle, the `lemmas` unique constraint and
/// [DismissedLemmas]: `language|text|part_of_speech`.
///
/// One definition, because the bundle browser compares these keys in memory —
/// the bundle and the user database are two SQLite handles with no `ATTACH`, so
/// no join can do it — and a key built two ways would silently show words the
/// user has already put away.
String lemmaKeyOf({
  required String language,
  required String text,
  required String partOfSpeech,
}) => '$language|$text|$partOfSpeech';

/// Local start of the review day containing [at], in epoch milliseconds.
///
/// A one-line delegate on purpose: [ReviewDay] is the single definition of the
/// day boundary, and a second implementation here is precisely how "today"
/// would come to mean two different things in the same session.
int startOfReviewDayMs(DateTime at, {int cutoffHour = 4}) =>
    ReviewDay.of(at, cutoffHour: cutoffHour).startMs;
