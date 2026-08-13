import 'package:flutter/material.dart';

import 'data/capture_repository.dart';
import 'data/db/app_database.dart';
import 'data/dictionary/bundled_dictionary.dart';
import 'domain/enrichment/enrichment_provider.dart';
import 'domain/enrichment/local_dictionary_provider.dart';
import 'features/capture/capture_screen.dart';
import 'theme/palabra_theme.dart';

/// Everything the app needs, wired once at startup.
///
/// Deliberately plain — no service locator or state-management package yet.
/// There is one screen; introducing an architecture before there is anything to
/// organise would be guessing at a shape we cannot see.
class PalabraServices {
  PalabraServices({
    required this.db,
    required this.dictionary,
    required this.enrichment,
    required this.capture,
  });

  final AppDatabase db;
  final BundledDictionary dictionary;
  final EnrichmentProvider enrichment;
  final CaptureRepository capture;

  static Future<PalabraServices> boot() async {
    final dictionary = await BundledDictionary.open();
    final db = AppDatabase();
    return PalabraServices(
      db: db,
      dictionary: dictionary,
      enrichment: LocalDictionaryProvider(dictionary),
      capture: CaptureRepository(db),
    );
  }
}

class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final PalabraServices services;

  static PalabraServices of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AppScope>()!
      .services;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      oldWidget.services != services;
}

class PalabraApp extends StatefulWidget {
  const PalabraApp({super.key});

  @override
  State<PalabraApp> createState() => _PalabraAppState();
}

class _PalabraAppState extends State<PalabraApp> {
  late final Future<PalabraServices> _boot = PalabraServices.boot();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Palabra',
      debugShowCheckedModeBanner: false,
      theme: PalabraTheme.light,
      home: FutureBuilder<PalabraServices>(
        future: _boot,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _BootFailure(error: snapshot.error!);
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  color: PalabraColors.terracotta,
                  strokeWidth: 2,
                ),
              ),
            );
          }
          return AppScope(
            services: snapshot.data!,
            child: const CaptureScreen(),
          );
        },
      ),
    );
  }
}

class _BootFailure extends StatelessWidget {
  const _BootFailure({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No se pudo abrir el diccionario.',
                  style: PalabraTheme.spanishWordSmall),
              const SizedBox(height: 12),
              Text('$error', style: PalabraTheme.label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
