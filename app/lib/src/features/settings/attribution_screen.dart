import 'dart:async';

import 'package:drift/drift.dart' hide Column, Table;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../app.dart';
import '../../data/db/app_database.dart';
import '../../data/db/tables.dart' show DataSource;
import '../../data/queries.dart';
import '../../diagnostics/error_log.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// The licence condition, discharged on screen. **Not a credits page.**
///
/// The bundled dictionary is derived from the Russian Wiktionary, so it is
/// CC BY-SA — not a choice anybody made, a consequence — and §3(a) requires,
/// "in any reasonable manner based on the medium", six things to travel with the
/// material. All six are on this screen, in this order:
///
///  1. the creator — «Русский Викисловарь … и его участники», with the
///     extraction step named, because Wiktextract is what actually produced the
///     rows and crediting only Wiktionary would misstate the chain;
///  2. a URI to the source material;
///  3. the licence NAME;
///  4. the licence URI **and its full text**, because this app must satisfy the
///     condition with no network at all — a URI alone discharges nothing on a
///     phone in aeroplane mode, which is the phone this product is designed for;
///  5. an indication that the material was modified, plus a statement of WHAT
///     was changed (§3(a)(1)(B) asks for both, and "modified" alone is the half
///     everybody ships);
///  6. the disclaimer-of-warranties notice and the §2(a)(5)(B) statement that no
///     further restrictions are imposed.
///
/// **Every URI is SELECTABLE TEXT and never a tappable link.** Nothing in this
/// app may initiate a network request; `url_launcher` is a forbidden dependency
/// and `no_network_test.dart` fails the build if it appears at any depth. A user
/// who wants the page copies the address — which is one long-press, and which is
/// also what makes the promise on the settings screen literally true.
///
/// Two more notices are here because the app DISTRIBUTES the code they cover:
/// FSRS is vendored into `lib/src/domain/srs/` under MIT, and MIT requires the
/// notice to ship with the distribution — a header comment in a `.dart` file is
/// not sufficient, because compiled Dart ships no source. The two OFL fonts are
/// committed assets for the same reason; their full texts are on the standard
/// licence page, which `main()` registers all four entries with.
class AttributionScreen extends StatefulWidget {
  const AttributionScreen({super.key});

  /// The full CC BY-SA 4.0 text, shipped as an asset so it is readable offline.
  static const licenseAsset = 'assets/legal/CC-BY-SA-4.0.txt';

  /// The MIT notice covering the vendored FSRS implementation.
  static const fsrsLicenseAsset = 'assets/legal/MIT-fsrs.txt';

  @override
  State<AttributionScreen> createState() => _AttributionScreenState();
}

class _AttributionScreenState extends State<AttributionScreen> {
  String? _ccBySa;
  String? _mit;

  /// Senses in the USER's database, by provenance. See [_readLocalRows].
  _LocalRows? _local;

  PalabraServices? _services;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLicenses());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_loadLocalRows(services.db));
  }

  /// Reads both licence texts off the asset bundle.
  ///
  /// Eagerly, not when the expander opens: this screen exists to satisfy a
  /// licence condition, and a licence text that fails to load the moment
  /// somebody looks for it is the one failure mode that matters here. Loading
  /// now means a failure is visible immediately and recorded, rather than
  /// surfacing as an empty expander.
  Future<void> _loadLicenses() async {
    try {
      final ccBySa = await rootBundle.loadString(
        AttributionScreen.licenseAsset,
      );
      final mit = await rootBundle.loadString(
        AttributionScreen.fsrsLicenseAsset,
      );
      if (!mounted) return;
      setState(() {
        _ccBySa = ccBySa;
        _mit = mit;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'attribution licenses');
    }
  }

  Future<void> _loadLocalRows(AppDatabase db) async {
    try {
      final rows = await _readLocalRows(db);
      if (!mounted) return;
      setState(() => _local = rows);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'attribution counts');
    }
  }

  /// Counts the user's own senses by [DataSource], in one query.
  ///
  /// The screen must claim Wiktionary provenance ONLY for rows that actually
  /// have it. A user who has rewritten forty glosses owns those forty, the
  /// ai-filled ones were written at build time by a model, and stating one
  /// number for all three would be the over-claim this whole screen exists to
  /// avoid.
  ///
  /// Three conditional aggregates rather than a `GROUP BY`: they are read
  /// together, always, and this way the absent categories come back as 0
  /// instead of as missing rows the caller has to default.
  static Future<_LocalRows> _readLocalRows(AppDatabase db) async {
    final senses = db.senses;
    final openData = senses.id.count(
      filter: senses.dataSource.equalsValue(DataSource.openData),
    );
    final aiFilled = senses.id.count(
      filter: senses.dataSource.equalsValue(DataSource.aiFilled),
    );
    final user = senses.id.count(
      filter: senses.dataSource.equalsValue(DataSource.user),
    );

    final query = db.selectOnly(senses)
      ..addColumns([openData, aiFilled, user])
      ..where(alive(senses));

    final row = await query.getSingle();
    return _LocalRows(
      openData: row.read(openData) ?? 0,
      aiFilled: row.read(aiFilled) ?? 0,
      user: row.read(user) ?? 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final meta = AppScope.of(context).dictionary.meta;
    // Read from the bundle's own manifest, never from a constant here: every
    // number on this screen is a factual claim about the shipped artifact, and
    // a rebuilt bundle must change the claim without anybody remembering to.
    final aiFilled = int.tryParse(meta['ai_filled'] ?? '') ?? 0;
    final senses = int.tryParse(meta['senses'] ?? '') ?? 0;
    final local = _local;

    return PalabraScreen(
      title: l10n.attributionTitle,
      gutter: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.lg,
          PalabraSpacing.gutter,
          PalabraSpacing.xxl,
        ),
        children: [
          // --- the dictionary: all six §3(a) elements -----------------------
          PalabraSectionLabel(l10n.attributionSectionDictionary),

          // (a) creator, and the extraction step that actually produced the rows
          _Line(l10n.attributionCreator),
          _Line(l10n.attributionExtraction),

          // (b) a URI to the source material — selectable, never tappable
          _Uri(l10n.attributionSourceUri),
          const SizedBox(height: PalabraSpacing.md),

          // (c) the licence name and (d) its URI
          _Line(l10n.attributionLicenseName),
          _Uri(l10n.attributionLicenseUri),
          const SizedBox(height: PalabraSpacing.md),

          // (e) modified — and what was changed
          _Line(l10n.attributionModified),
          _Line(l10n.attributionRedistribution),

          // Disclosed separately and worded so it does NOT claim these rows are
          // independent original work: they are ours, they are redistributed
          // under the same licence, and they did not come from Wiktionary.
          _Line(l10n.attributionAiFilled(aiFilled, senses)),

          if (local != null)
            _Line(
              l10n.attributionLocalRows(
                local.openData,
                local.aiFilled,
                local.user,
              ),
            ),

          const SizedBox(height: PalabraSpacing.md),
          // (f) the warranty disclaimer and the no-further-restrictions notice
          _Line(l10n.attributionWarranty),
          _Line(l10n.attributionNoExtraRestrictions),

          _FullLicense(title: l10n.attributionFullLicenseTitle, text: _ccBySa),

          // --- the vendored algorithm ---------------------------------------
          const SizedBox(height: PalabraSpacing.xl),
          PalabraSectionLabel(l10n.attributionSectionAlgorithm),
          _Line(l10n.attributionFsrs),
          _FullLicense(title: l10n.attributionMitTitle, text: _mit),

          // --- the two bundled font families --------------------------------
          const SizedBox(height: PalabraSpacing.xl),
          PalabraSectionLabel(l10n.attributionSectionFonts),
          _Line(l10n.attributionFonts),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              // The OFL texts are long, unchanged and identical for both
              // families; Flutter's own licence page already renders them from
              // the entries `main()` registered, alongside every pub package.
              onPressed: () => PalabraRoutes.licenses(context),
              child: Text(l10n.settingsPackageLicenses),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sense counts in the user's own database, split by provenance.
class _LocalRows {
  const _LocalRows({
    required this.openData,
    required this.aiFilled,
    required this.user,
  });

  final int openData;
  final int aiFilled;
  final int user;
}

/// One paragraph of the notice.
class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
    child: Text(text, style: PalabraTypography.gloss),
  );
}

/// A URI, rendered as text a user can select and copy — never as a link.
///
/// This is the whole mechanism by which the app satisfies "provide the URI"
/// without ever being able to open one. [SelectableText] is deliberately not
/// `Text.rich` with a `TapGestureRecognizer`: a recogniser here would be one
/// refactor away from a launcher call, and `settings_test.dart` asserts that no
/// span on this screen carries one.
class _Uri extends StatelessWidget {
  const _Uri(this.uri);

  final String uri;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
    // Inter, not the serif: a URI read character by character is exactly the
    // string where a serif's ambiguities (l/I, rn/m) cost something.
    child: SelectableText(uri, style: PalabraTypography.numeric),
  );
}

/// The full licence text, one tap away and inside the page's own scroll view.
///
/// Collapsed by default because twenty thousand characters of legal English
/// above the Russian summary would bury the six elements that actually matter —
/// but present in the widget tree's scrollable, not behind a route, so "the text
/// ships with the app and is reachable offline" is a property of this screen
/// rather than of a navigation stack.
class _FullLicense extends StatelessWidget {
  const _FullLicense({required this.title, required this.text});

  final String title;

  /// Null until the asset has been read. A missing asset would be a packaging
  /// bug, and showing an expander that opens onto nothing would hide it.
  final String? text;

  @override
  Widget build(BuildContext context) {
    final body = text;
    if (body == null) return const SizedBox.shrink();

    return ExpansionTile(
      title: Text(title, style: PalabraTypography.labelStrong),
      children: [Text(body, style: PalabraTypography.textTheme.bodySmall)],
    );
  }
}
