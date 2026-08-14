import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/capture_repository.dart';
import '../../data/db/tables.dart';
import '../../data/triage_repository.dart';
import '../../domain/enrichment/enrichment_provider.dart';
import '../../theme/palabra_theme.dart';

/// The capture screen — the benchmark is that adding a word is faster than
/// opening Apple Notes and typing it there.
///
/// So: the field is focused on arrival, lookup happens while typing, and saving
/// is one tap on the meaning you meant. Nothing is confirmed twice.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final _controller = TextEditingController();
  final _glossController = TextEditingController();
  final _focus = FocusNode();

  Timer? _debounce;
  LemmaEnrichment? _result;
  String _query = '';
  bool _looked = false;
  bool _busy = false;
  List<InboxEntry> _inbox = const [];
  bool _inboxLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inboxLoaded) {
      _inboxLoaded = true;
      _reloadInbox();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _glossController.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    // Short enough to feel instant, long enough not to query on every keystroke.
    _debounce = Timer(const Duration(milliseconds: 180), () => _lookup(value));
  }

  Future<void> _lookup(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _result = null;
        _query = '';
        _looked = false;
      });
      return;
    }

    final provider = AppScope.of(context).enrichment;
    final found = await provider.lookup(query, lang: 'es', glossLang: 'ru');
    if (!mounted) return;
    setState(() {
      _result = found;
      _query = query;
      _looked = true;
    });
  }

  Future<void> _captureSense(
    LemmaEnrichment enrichment,
    SenseEnrichment sense,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      final result = await services.capture.captureSense(
        enrichment: enrichment,
        sense: sense,
      );
      // A repeat capture is not a duplicate — it is another encounter, so it
      // attaches a new Source to the same unit.
      await services.capture.addSource(
        learningUnitId: result.learningUnitId,
        kind: SourceKind.manual,
      );
      if (!mounted) return;
      _announce(enrichment.text, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _reset();
  }

  Future<void> _captureManual() async {
    final gloss = _glossController.text.trim();
    if (_busy || _query.isEmpty || gloss.isEmpty) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      final result = await services.capture.captureManual(
        word: _query,
        gloss: gloss,
        language: 'es',
      );
      await services.capture.addSource(
        learningUnitId: result.learningUnitId,
        kind: SourceKind.manual,
      );
      if (!mounted) return;
      _announce(_query, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _reset();
  }

  void _announce(String word, CaptureResult result) {
    // No conjugation count to report any more: a verb's presente forms are
    // created at promotion, not at capture, so capturing one adds exactly the
    // sense the user picked.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          result.wasAlreadyCaptured
              ? '«$word» уже был — добавлена ещё одна встреча'
              : '«$word» — в инбоксе',
        ),
      ),
    );
  }

  Future<void> _reset() async {
    _controller.clear();
    _glossController.clear();
    if (mounted) {
      setState(() {
        _result = null;
        _query = '';
        _looked = false;
      });
      _focus.requestFocus();
    }
    await _reloadInbox();
  }

  Future<void> _reloadInbox() async {
    // Reading the Inbox moved out of CaptureRepository, which is write-only
    // now. Built here rather than injected because this whole screen is
    // rewritten against the shell's service graph in the next step; a field on
    // PalabraServices would be a seam nobody keeps.
    final triage = TriageRepository(AppScope.of(context).db);
    final entries = await triage.hydrate(await triage.inboxIds());
    if (!mounted) return;
    setState(() => _inbox = entries.take(50).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Palabra',
          style: TextStyle(
            fontFamily: 'Georgia',
            fontFamilyFallback: ['Literata', 'serif'],
            fontSize: 20,
            color: PalabraColors.terracotta,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Источники и лицензия',
            icon: const Icon(Icons.info_outline, size: 20),
            onPressed: _showAttribution,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildField(),
            const Divider(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.search,
        style: PalabraTheme.spanishWord,
        cursorColor: PalabraColors.terracotta,
        decoration: const InputDecoration(
          hintText: 'una palabra…',
          hintStyle: TextStyle(
            fontFamily: 'Georgia',
            fontFamilyFallback: ['Literata', 'serif'],
            fontStyle: FontStyle.italic,
            fontSize: 30,
            color: PalabraColors.muted,
          ),
        ),
        onChanged: _onChanged,
        onSubmitted: _lookup,
      ),
    );
  }

  Widget _buildBody() {
    if (_query.isEmpty) return _buildInbox();
    if (!_looked) return const SizedBox.shrink();

    final result = _result;
    if (result == null) return _buildMiss();
    return _buildHit(result);
  }

  Widget _buildHit(LemmaEnrichment result) {
    final matched = result.matchedForm;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        if (matched != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '«${matched.form}» — это ${matched.pronoun}, '
              '${matched.tense} от:',
              style: PalabraTheme.label,
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(result.text, style: PalabraTheme.spanishWord),
            ),
            const SizedBox(width: 10),
            if (result.ipa != null)
              Text(result.ipa!, style: PalabraTheme.label),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          [
            result.partOfSpeech.replaceAll('|', ' · '),
            if (result.frequencyRank != null) '#${result.frequencyRank}',
            if (result.dataSource == DataSource.aiFilled) 'ai',
          ].join('   '),
          style: PalabraTheme.label,
        ),
        const SizedBox(height: 24),
        const Text('ЗНАЧЕНИЕ — ВЫБЕРИТЕ ТО, ЧТО ВЫ ВСТРЕТИЛИ',
            style: PalabraTheme.label),
        const SizedBox(height: 8),
        for (final sense in result.senses)
          _SenseTile(
            sense: sense,
            enabled: !_busy,
            onTap: () => _captureSense(result, sense),
          ),
        if (result.isVerb && result.conjugations.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'глагол — вместе с ним в инбокс попадут '
            '${result.conjugations.length} форм presente',
            style: PalabraTheme.label,
          ),
        ],
      ],
    );
  }

  Widget _buildMiss() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      children: [
        Text(_query, style: PalabraTheme.spanishWord),
        const SizedBox(height: 6),
        const Text('НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ',
            style: PalabraTheme.label),
        const SizedBox(height: 16),
        TextField(
          controller: _glossController,
          style: PalabraTheme.gloss,
          cursorColor: PalabraColors.terracotta,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'перевод…'),
          onSubmitted: (_) => _captureManual(),
        ),
        const Divider(),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy ? null : _captureManual,
            style: TextButton.styleFrom(
              foregroundColor: PalabraColors.terracotta,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            child: const Text('Сохранить в инбокс'),
          ),
        ),
      ],
    );
  }

  Widget _buildInbox() {
    if (_inbox.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(24, 40, 24, 0),
        child: Text(
          'Тихий архив слов, с которыми вы живёте.\n'
          'Начните с любого — запишите его выше.',
          style: PalabraTheme.gloss,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      itemCount: _inbox.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('ИНБОКС — ${_inbox.length}',
                style: PalabraTheme.label),
          );
        }
        final entry = _inbox[index - 1];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.headword, style: PalabraTheme.spanishWordSmall),
            const SizedBox(height: 2),
            Text(entry.gloss, style: PalabraTheme.gloss),
          ],
        );
      },
    );
  }

  void _showAttribution() {
    final meta = AppScope.of(context).dictionary.meta;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: PalabraColors.cream,
        title: const Text('Словарь', style: PalabraTheme.spanishWordSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${meta['lemmas'] ?? '?'} слов, '
              '${meta['senses'] ?? '?'} значений '
              '(${meta['lang']}→${meta['gloss_lang']})',
              style: PalabraTheme.gloss,
            ),
            const SizedBox(height: 12),
            // CC BY-SA is a condition of shipping this data, not a footnote:
            // the licence requires visible attribution.
            Text(meta['source'] ?? '', style: PalabraTheme.label),
            const SizedBox(height: 8),
            Text(meta['license'] ?? '', style: PalabraTheme.label),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: PalabraColors.terracotta,
            ),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }
}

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
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(sense.gloss, style: PalabraTheme.gloss)),
            const SizedBox(width: 12),
            const Icon(
              Icons.add,
              size: 18,
              color: PalabraColors.terracotta,
            ),
          ],
        ),
      ),
    );
  }
}
