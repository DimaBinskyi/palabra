import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../diagnostics/error_log.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// «Журнал ошибок» — the on-device error log, shown to the person it is about.
///
/// There is no crash reporting in this product — no Sentry, no Firebase, no
/// endpoint of any kind — so `Documents/diagnostics/errors.log` is the ENTIRE
/// record of what has gone wrong on this phone, and the share sheet is the only
/// way it can leave. Until this screen existed the only thing Settings offered
/// was «Отправить отчёт», which handed that file straight to the share sheet
/// unseen: an app whose single loudest promise is «ни один байт не уходит в
/// сеть» was asking the user to send a file they had no way to read first. It
/// also left [ErrorLog.clear] unreachable, so a log that had once filled with
/// noise stayed that way.
///
/// Three things, in this order: what the file is, what can be done with it, and
/// then the file.
///
/// **Newest entry first, one widget per entry.** The log is capped at 200 KB
/// and rotates through a second file, so a bad week really can hold a few
/// hundred thousand characters; one `SelectableText` over all of it is a single
/// text layout that stalls the screen it is meant to explain. A lazy list of
/// entries costs nothing and puts the failure the user came to look at — the
/// most recent one — at the top.
class ErrorLogScreen extends StatefulWidget {
  const ErrorLogScreen({super.key});

  @override
  State<ErrorLogScreen> createState() => _ErrorLogScreenState();
}

class _ErrorLogScreenState extends State<ErrorLogScreen> {
  /// Null while the file is being read; empty when there is nothing in it.
  List<String>? _entries;

  /// The whole file, verbatim, for the share sheet.
  String _raw = '';

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final log = ErrorLog.installed;
    if (log == null) {
      // Only reachable when `main()` did not run — a test harness that pumped
      // the widget tree directly. An empty log is the honest answer.
      if (mounted) setState(() => _entries = const []);
      return;
    }
    try {
      // Writes are queued, so a failure recorded a moment ago would otherwise
      // be missing from the very screen opened to look at it.
      await log.flush();
      final text = await log.read();
      if (!mounted) return;
      setState(() {
        _raw = text;
        _entries = ErrorLog.splitEntries(text).reversed.toList();
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'error log read');
      if (!mounted) return;
      setState(() => _entries = const []);
    }
  }

  /// Hands the log to the system share sheet. The app opens no connection.
  Future<void> _send() async {
    if (_busy || _raw.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await SharePlus.instance.share(
        ShareParams(text: _raw, subject: l10n.settingsSendReport),
      );
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'send report');
      if (!mounted) return;
      PalabraMessenger.show(context, l10n.errorTitle);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Empties both files.
  ///
  /// No confirmation: nothing here is the user's data — it is the app's account
  /// of its own failures — and a modal in front of "delete the crash log" is
  /// ceremony over something with no consequence.
  Future<void> _clear() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await ErrorLog.installed?.clear();
      if (!mounted) return;
      setState(() {
        _raw = '';
        _entries = const [];
      });
      PalabraMessenger.show(context, l10n.settingsErrorLogCleared);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'error log clear');
      if (!mounted) return;
      PalabraMessenger.show(context, l10n.errorTitle);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = _entries;

    return PalabraScreen(
      title: l10n.settingsErrorLog,
      gutter: false,
      child: entries == null
          ? const SizedBox.shrink()
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                PalabraSpacing.gutter,
                PalabraSpacing.lg,
                PalabraSpacing.gutter,
                PalabraSpacing.xxl,
              ),
              // The header, then one row per entry.
              itemCount: entries.length + 1,
              itemBuilder: (context, index) {
                if (index > 0) return _Entry(entries[index - 1]);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.settingsErrorLogExplain,
                      style: PalabraTypography.gloss,
                    ),
                    const SizedBox(height: PalabraSpacing.lg),
                    // Wrap, not Row: «Отправить отчёт» and «Очистить журнал»
                    // side by side are wider than a phone at accessibility text
                    // sizes, and a Row would then overflow rather than stack.
                    Wrap(
                      spacing: PalabraSpacing.sm,
                      runSpacing: PalabraSpacing.sm,
                      children: [
                        OutlinedButton(
                          onPressed: _busy || entries.isEmpty
                              ? null
                              : () => unawaited(_send()),
                          child: Text(l10n.settingsSendReport),
                        ),
                        TextButton(
                          onPressed: _busy || entries.isEmpty
                              ? null
                              : () => unawaited(_clear()),
                          child: Text(l10n.settingsErrorLogClear),
                        ),
                      ],
                    ),
                    const SizedBox(height: PalabraSpacing.lg),
                    if (entries.isEmpty)
                      PalabraEmptyState(title: l10n.settingsErrorLogEmpty),
                  ],
                );
              },
            ),
    );
  }
}

/// One recorded failure, selectable so it can be copied out by hand.
///
/// [SelectableText] and never a link or a "report" button: copying is the whole
/// interaction, and it is also what lets a user send one entry instead of the
/// entire file when the rest is none of anybody's business.
class _Entry extends StatelessWidget {
  const _Entry(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: PalabraSpacing.md),
    child: SelectableText(
      text,
      // Inter, not the serif: this is a stack trace, and it is read character by
      // character or not at all.
      style: PalabraTypography.textTheme.bodySmall,
    ),
  );
}
