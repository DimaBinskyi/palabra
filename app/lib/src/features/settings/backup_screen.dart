import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' show openFile;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/backup/archive_service.dart';
import '../../diagnostics/error_log.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// Export and restore — the only layer of data safety that survives losing the
/// phone.
///
/// Palabra has no server, no account and no sync, so the copy on this device is
/// the only copy of the archive in existence. Platform backup covers the
/// ordinary cases; this screen covers the ones it does not, and it is reachable
/// from the honesty block at the very top of Settings rather than buried under
/// «О приложении», because a fix nobody finds is not a fix.
///
/// **Import REPLACES. It never merges, and the screen says so before the file
/// picker opens.** Two divergent FSRS histories cannot be reconciled without the
/// sync machinery this product deliberately does not have, and a merge that
/// guesses produces schedules that are wrong in ways nobody can see. The
/// destruction is guarded three times: the warning above the button, a typed
/// «заменить», and the automatic pre-import copy `ArchiveService` takes of the
/// live database a moment before the swap.
class BackupScreen extends StatefulWidget {
  const BackupScreen({this.pickArchive, super.key});

  /// Chooses the archive to restore from. Returns null when the user backs out.
  ///
  /// Injected so a widget test can hand in a file it built itself: the real
  /// implementation opens the system document picker, which no test can drive
  /// and which is the one thing on this screen that is not worth faking at a
  /// lower level.
  final Future<File?> Function()? pickArchive;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;

  /// Set once a restore has actually happened. See [_Restored].
  RestoreReport? _restored;

  /// A restore that got far enough to close the database but not far enough to
  /// finish. The data on disk is untouched; the running app is not.
  String? _deadEnd;

  /// The automatic pre-restore copies on disk, newest first.
  ///
  /// Read once when the screen opens and again after a restore takes a new one.
  /// Each entry costs one read-only sqlite open (for the word count), and there
  /// are at most `ArchiveService.safetyCopiesKept` of them.
  List<SafetyCopy> _safetyCopies = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_loadSafetyCopies());
  }

  Future<void> _loadSafetyCopies() async {
    try {
      final copies = await AppScope.of(context).archive.safetyCopies();
      if (!mounted) return;
      setState(() => _safetyCopies = copies);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'safety copies');
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await BackupActions.export(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The whole restore, in the order that keeps a mistake recoverable.
  ///
  /// Pick, then READ the manifest, then confirm against what it says, and only
  /// then replace. Reading first is what makes the confirmation honest: the user
  /// is told the date and the size of the archive they are about to become,
  /// which is the difference between confirming an action and confirming a
  /// filename.
  Future<void> _import() async {
    if (_busy) return;

    final picker = widget.pickArchive ?? _pickArchiveFile;
    final file = await picker();
    if (file == null || !mounted) return;

    final archive = AppScope.of(context).archive;
    await _replace(
      logContext: 'archive import',
      // Non-destructive: this only decodes the zip and parses the manifest, so
      // a wrong file fails here with the user's own archive untouched.
      summarise: (l10n) async {
        final manifest = await archive.inspect(file);
        return _summary(
          l10n,
          DateTime.tryParse(manifest.exportedAt),
          manifest.unitCount,
        );
      },
      replace: () => archive.import(file),
    );
  }

  /// «Вернуться к ней» — the undo for a restore that replaced the wrong thing.
  ///
  /// Behind the SAME typed confirmation as restoring a file, because it is the
  /// same destructive act with the same consequence: whatever is in the app now
  /// is gone. That it is the app's own automatic copy makes it no less final.
  Future<void> _restoreSafetyCopy(SafetyCopy copy) async {
    if (_busy) return;

    final archive = AppScope.of(context).archive;
    await _replace(
      logContext: 'safety copy restore',
      summarise: (l10n) async =>
          _summary(l10n, copy.takenAt, copy.unitCount),
      replace: () => archive.restoreFromDatabase(copy.file),
    );
  }

  /// Confirm, then replace, then stop. Shared by both sources.
  ///
  /// One implementation because the guarantees have to be identical: the same
  /// typed word, the same named failures, and the same refusal to carry on
  /// after the point of no return. Two copies of this would drift, and the half
  /// that drifted would be the half nobody exercises until the day it matters.
  Future<void> _replace({
    required Future<String> Function(AppLocalizations l10n) summarise,
    required Future<RestoreReport> Function() replace,
    required String logContext,
  }) async {
    setState(() => _busy = true);
    try {
      final summary = await summarise(AppLocalizations.of(context));
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _ReplaceConfirmation(summary: summary),
      );
      if (confirmed != true || !mounted) return;

      final report = await replace();
      if (!mounted) return;
      setState(() => _restored = report);
    } on ArchiveException catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: logContext);
      if (!mounted) return;
      final message = backupProblemMessage(
        AppLocalizations.of(context),
        error.problem,
      );
      // `migrationFailed` is the one problem raised AFTER the live database has
      // been closed — every other check runs before. The file on disk is intact
      // either way, but every repository this app holds is dead, so the screen
      // has to stop rather than pretend it can carry on.
      if (error.problem == ArchiveProblem.migrationFailed) {
        setState(() => _deadEnd = message);
      } else {
        PalabraMessenger.show(context, message);
      }
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: logContext);
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// «копия от 14 августа 2026 г. · 812 слов».
  ///
  /// The date is dropped rather than the whole line when it cannot be read: a
  /// copy with an unreadable stamp is still restorable — the reader is
  /// deliberately lenient about everything except the schema version — so the
  /// word count stands alone rather than blocking it.
  static String _summary(AppLocalizations l10n, DateTime? at, int units) =>
      at == null
      ? l10n.wordsCount(units)
      : l10n.backupArchiveSummary(at.toLocal(), l10n.wordsCount(units));

  /// The system document picker, with no type filter at all.
  ///
  /// Filtering on `.palabra` looks tidier and is the wrong trade: the extension
  /// maps to no MIME type and no UTI, so on some Android file providers and in
  /// iCloud Drive the user's own backup would simply not be selectable — a dead
  /// end with no way out from inside the app. `ArchiveService` validates what
  /// comes back thoroughly (zip signature, manifest, the four v1 tables, the
  /// schema version) and names each failure, so a wrong pick costs one sentence.
  static Future<File?> _pickArchiveFile() async {
    final picked = await openFile();
    return picked == null ? null : File(picked.path);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final restored = _restored;
    final deadEnd = _deadEnd;

    if (restored != null || deadEnd != null) {
      return _Restored(report: restored, problem: deadEnd);
    }

    return PalabraScreen(
      title: l10n.backupTitle,
      gutter: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.lg,
          PalabraSpacing.gutter,
          PalabraSpacing.xxl,
        ),
        children: [
          Text(l10n.backupExportDescription, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _busy ? null : _export,
              child: Text(l10n.backupExportAction),
            ),
          ),

          const SizedBox(height: PalabraSpacing.xxl),
          const Divider(),
          const SizedBox(height: PalabraSpacing.lg),

          // The warning comes BEFORE the button, always. A destructive action
          // explained after the tap is an apology, not a choice.
          Text(l10n.backupImportWarning, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: _busy ? null : _import,
              child: Text(l10n.backupImportAction),
            ),
          ),
          const SizedBox(height: PalabraSpacing.sm),
          Text(l10n.backupImportSafetyCopy, style: PalabraTypography.label),

          const SizedBox(height: PalabraSpacing.xxl),
          const Divider(),
          const SizedBox(height: PalabraSpacing.lg),

          // The section is shown even when it is empty. The sentence above the
          // import button promises a copy; a user deciding whether to type
          // «заменить» needs to see WHERE that copy will appear before they
          // find out whether they needed it.
          PalabraSectionLabel(l10n.backupSafetySection),
          Text(l10n.backupSafetyExplain, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.md),
          if (_safetyCopies.isEmpty)
            Text(l10n.backupSafetyEmpty, style: PalabraTypography.label)
          else
            for (final copy in _safetyCopies)
              Padding(
                padding: const EdgeInsets.only(bottom: PalabraSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _summary(l10n, copy.takenAt, copy.unitCount),
                      style: PalabraTypography.numeric,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => unawaited(_restoreSafetyCopy(copy)),
                        child: Text(l10n.backupSafetyRestore),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Export, in one place, because two screens offer it.
///
/// Settings puts an export button directly under the sentence «Резервная копия —
/// на вас.», which is the whole point of saying it there; this screen offers the
/// same thing with room to explain it. One implementation, so the date stamp and
/// the confirmation can never diverge between them.
abstract final class BackupActions {
  /// Writes the archive, hands it to the share sheet, and stamps the date.
  ///
  /// `lastExportAt` is written only when the share sheet reports that a
  /// destination was actually chosen. A file written into a temp directory that
  /// the user then dismissed is not a backup, and recording it as one would make
  /// the most honest number on the settings screen a lie.
  static Future<void> export(BuildContext context) async {
    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final result = await services.archive.export();
      if (result.shared) {
        await services.settings.setLastExportAt(services.clock.nowMs());
      }
      if (!context.mounted || !result.shared) return;
      PalabraMessenger.show(context, l10n.backupExportDone);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'archive export');
      if (!context.mounted) return;
      PalabraMessenger.show(context, l10n.errorTitle);
    }
  }
}

/// One Russian sentence per [ArchiveProblem].
///
/// The data layer answers with an enum precisely so this mapping lives here: a
/// repository has no business holding user-facing copy, and "не удалось" for all
/// six would throw away the only information the user needs to fix it — whether
/// they picked the wrong file, an archive from a newer build, or something
/// genuinely broken.
String backupProblemMessage(AppLocalizations l10n, ArchiveProblem problem) =>
    switch (problem) {
      ArchiveProblem.unreadableArchive => l10n.backupProblemUnreadable,
      ArchiveProblem.manifestMissing ||
      ArchiveProblem.manifestMalformed => l10n.backupProblemManifest,
      ArchiveProblem.fromNewerVersion => l10n.backupProblemNewerVersion,
      ArchiveProblem.databaseMissing ||
      ArchiveProblem.databaseUnreadable => l10n.backupProblemDatabase,
      ArchiveProblem.migrationFailed => l10n.backupProblemMigration,
    };

/// The typed confirmation. Nothing else on this screen can destroy data.
///
/// A word to TYPE rather than a second «Вы уверены?»: a confirm dialog is
/// dismissed by muscle memory, and this is the one action in the product that
/// cannot be undone from inside the app. What the user is replacing is stated
/// above the field — the date and word count of whatever they picked — so the
/// sentence they are agreeing to is about their data and not about a filename.
class _ReplaceConfirmation extends StatefulWidget {
  const _ReplaceConfirmation({required this.summary});

  /// «копия от 14 августа 2026 г. · 812 слов», built by the caller.
  ///
  /// A finished sentence rather than a manifest, because the two sources this
  /// dialog now serves describe themselves differently — an exported archive
  /// through its manifest, an automatic pre-restore copy through its filename
  /// stamp and a `COUNT(*)` — and the dialog's job is the same either way.
  final String summary;

  @override
  State<_ReplaceConfirmation> createState() => _ReplaceConfirmationState();
}

class _ReplaceConfirmationState extends State<_ReplaceConfirmation> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  /// Whether what has been typed is the confirmation word.
  ///
  /// Trimmed and case-folded, and that is not a loosening: a Russian phone
  /// keyboard capitalises the first letter of an empty field by default, so
  /// rejecting «Заменить» would leave a user staring at a disabled button with
  /// the right word visibly in front of them. The word itself still has to be
  /// typed in full.
  bool _matches(AppLocalizations l10n) =>
      _typed.text.trim().toLowerCase() ==
      l10n.backupImportConfirmWord.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AlertDialog(
      // Scrollable, because this dialog holds four paragraphs and a text field
      // and it is the one place in the app where a keyboard is open on top of a
      // dialog. Without it, an accessibility text size or a short screen pushes
      // the field and the «Заменить» button off the bottom of an AlertDialog
      // that does not scroll — leaving the user unable to confirm OR to read
      // what they are confirming.
      scrollable: true,
      title: Text(l10n.backupImportAction),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.summary,
            style: PalabraTypography.numeric,
          ),
          const SizedBox(height: PalabraSpacing.md),
          Text(l10n.backupImportWarning, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          TextField(
            controller: _typed,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: l10n.backupImportConfirmPrompt,
            ),
            // Rebuilds the actions below, which is what enables the button.
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _matches(l10n)
              ? () => Navigator.of(context).pop(true)
              : null,
          child: Text(l10n.backupImportConfirmAction),
        ),
      ],
    );
  }
}

/// Where the screen ends up after a restore, successful or not.
///
/// `ArchiveService.import` closes the live `AppDatabase` before it swaps the
/// file, so from that moment every repository in the running service graph is
/// dead — including on failure. Back is therefore refused: it would return to a
/// Settings screen whose repositories are closed.
///
/// **The one control on it re-runs boot.** This screen used to end in the
/// sentence «Закройте приложение и откройте снова» and NOTHING else — measured
/// on a device: zero buttons, zero back arrows, the app unusable until the
/// person performed the iOS force-quit gesture (swipe up, then swipe the card
/// up again in the app switcher). That is not a gesture the user restoring
/// their only backup can be assumed to know, and a user who merely pressed Home
/// and came back found the same dead screen, because backgrounding does not
/// restart the Dart isolate. [AppRestart] rebuilds the graph from the file that
/// was just swapped in and drops every route standing on the old one, which is
/// the same thing a relaunch does and is one tap.
///
/// It still does NOT call `SystemNavigator.pop()`. An app that closes itself is
/// against Apple's guidelines and reads as a crash on both platforms, which is
/// the last impression to leave after a successful restore of somebody's only
/// archive.
class _Restored extends StatelessWidget {
  const _Restored({required this.report, required this.problem});

  final RestoreReport? report;

  /// Set instead of [report] when the restore failed after the point of no
  /// return. The data on disk is untouched; this app instance is not.
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Null only in a widget test that pumped this screen without `PalabraApp`.
    // There the old instruction is still the honest one.
    final restart = AppRestart.maybeOf(context);

    return PopScope(
      // Back would return to a Settings screen whose repositories are closed.
      canPop: false,
      child: PalabraScreen(
        title: l10n.backupTitle,
        // `PopScope` already refuses the pop, so the automatic back arrow would
        // render as a control that does nothing. An empty leading removes it
        // rather than leaving a dead affordance on the one screen where the
        // user most needs to believe what they are being told.
        leading: const SizedBox.shrink(),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.xxl),
          children: [
            Text(
              problem ?? l10n.backupImportDone,
              style: PalabraTypography.textTheme.headlineSmall,
            ),
            const SizedBox(height: PalabraSpacing.md),
            if (report != null) ...[
              Text(l10n.backupImportSafetyCopy, style: PalabraTypography.gloss),
              const SizedBox(height: PalabraSpacing.md),
            ],
            Text(
              restart == null
                  ? l10n.backupRestartRequired
                  : l10n.backupRestartExplain,
              style: PalabraTypography.gloss,
            ),
            if (restart != null) ...[
              const SizedBox(height: PalabraSpacing.lg),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: restart,
                  child: Text(l10n.backupRestartAction),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
