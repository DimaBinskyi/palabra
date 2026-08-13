import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/palabra_colors.dart';
import '../theme/palabra_spacing.dart';
import 'palabra_error_view.dart';

/// The one place a `StreamBuilder` is allowed to appear.
///
/// Every list in this product is a projection of the local database and Drift
/// already gives an auto-invalidating stream per query, so there is no state
/// package and no second cache — but there is one thing every call site would
/// otherwise get wrong, and this is it: **what to show before the first event.**
///
/// A local SQLite query returns in single-digit milliseconds. A spinner for 6ms
/// is a flash of anxiety, not information, and the brief forbids endless
/// loaders outright. So: nothing at all for the first 150ms, and only if the
/// query is genuinely slow, static sand-coloured blocks the shape of the rows
/// that are coming. Never a spinner, never a shimmer — a shimmer animates to
/// suggest progress it cannot know about.
class PalabraAsync<T> extends StatefulWidget {
  const PalabraAsync({
    required this.stream,
    required this.builder,
    this.initialData,
    this.empty,
    this.isEmpty,
    this.skeletonLines = 3,
    this.skeletonPadding,
    super.key,
  });

  final Stream<T> stream;
  final Widget Function(BuildContext context, T data) builder;
  final T? initialData;

  /// Shown instead of [builder] when the data is empty. Without it an empty
  /// collection simply builds normally, which is right for a screen that draws
  /// its own header above the list.
  final Widget? empty;

  /// Defaults to "an empty `Iterable` is empty"; pass one for record types.
  final bool Function(T data)? isEmpty;

  final int skeletonLines;
  final EdgeInsetsGeometry? skeletonPadding;

  @override
  State<PalabraAsync<T>> createState() => _PalabraAsyncState<T>();
}

class _PalabraAsyncState<T> extends State<PalabraAsync<T>> {
  static const _quietPeriod = Duration(milliseconds: 150);

  Timer? _timer;
  bool _showSkeleton = false;

  @override
  void initState() {
    super.initState();
    _startQuietPeriod();
  }

  @override
  void didUpdateWidget(PalabraAsync<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new stream is a new wait, and it deserves the same silence.
    if (oldWidget.stream != widget.stream) {
      _showSkeleton = false;
      _startQuietPeriod();
    }
  }

  void _startQuietPeriod() {
    _timer?.cancel();
    _timer = Timer(_quietPeriod, () {
      if (mounted) setState(() => _showSkeleton = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _isEmpty(T data) {
    final predicate = widget.isEmpty;
    if (predicate != null) return predicate(data);
    return data is Iterable && data.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<T>(
      stream: widget.stream,
      initialData: widget.initialData,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return PalabraErrorView(error: snapshot.error!, compact: true);
        }
        if (!snapshot.hasData) {
          if (!_showSkeleton) return const SizedBox.shrink();
          return _Skeleton(
            lines: widget.skeletonLines,
            padding: widget.skeletonPadding,
          );
        }

        final data = snapshot.data as T;
        final empty = widget.empty;
        if (empty != null && _isEmpty(data)) return empty;
        return widget.builder(context, data);
      },
    );
  }
}

/// Static blocks in the shape of the rows that are coming. The widths repeat on
/// a fixed cycle rather than being random, so the same screen never renders two
/// different skeletons and a golden test stays a golden test.
class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.lines, this.padding});

  static const _widths = [0.62, 0.88, 0.44, 0.74];

  final int lines;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        padding:
            padding ??
            const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.lg,
              PalabraSpacing.gutter,
              0,
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < lines; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: PalabraSpacing.lg),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: _widths[i % _widths.length],
                  child: Container(
                    height: 14,
                    decoration: const BoxDecoration(
                      color: PalabraColors.sandTint,
                      borderRadius: PalabraSpacing.cardRadius,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
