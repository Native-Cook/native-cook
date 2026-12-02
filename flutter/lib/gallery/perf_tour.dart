import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'block.dart';

/// A release build made with `--dart-define=NC_PERF_TOUR=true` opens every block in turn and prints
/// one `NCPERF` line per block (logcat on Android): frame build and raster times in microseconds at
/// the 50th, 90th and 99th percentile, measured for [window] after [warmUp]. Used by
/// docs/flutter-port/tools/perfcheck.sh; the normal app never builds it.
class PerfTour extends StatefulWidget {
  const PerfTour({
    super.key,
    required this.blocks,
    this.from = 0,
    this.warmUp = const Duration(seconds: 4),
    this.window = const Duration(seconds: 6),
  });

  final List<Block> blocks;
  final int from;
  final Duration warmUp;
  final Duration window;

  @override
  State<PerfTour> createState() => _PerfTourState();
}

class _PerfTourState extends State<PerfTour> {
  late int _index = widget.from;
  final _timings = <FrameTiming>[];
  bool _collecting = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _run();
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> list) {
    if (_collecting) _timings.addAll(list);
  }

  Future<void> _run() async {
    while (mounted && _index < widget.blocks.length) {
      await Future<void>.delayed(widget.warmUp);
      _timings.clear();
      _collecting = true;
      await Future<void>.delayed(widget.window);
      _collecting = false;
      _report(widget.blocks[_index].slug);
      if (!mounted) return;
      setState(() => _index++);
    }
    // ignore: avoid_print
    print('NCPERF done');
  }

  void _report(String slug) {
    int p(List<int> v, double q) =>
        v.isEmpty ? 0 : v[((v.length - 1) * q).round()];
    final build = [for (final t in _timings) t.buildDuration.inMicroseconds]
      ..sort();
    final raster = [for (final t in _timings) t.rasterDuration.inMicroseconds]
      ..sort();
    // ignore: avoid_print
    print(
      'NCPERF $slug frames=${_timings.length} '
      'build50=${p(build, .5)} build90=${p(build, .9)} build99=${p(build, .99)} '
      'raster50=${p(raster, .5)} raster90=${p(raster, .9)} raster99=${p(raster, .99)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.blocks.length) return const SizedBox.expand();
    final block = widget.blocks[_index];
    return KeyedSubtree(key: ValueKey(block.slug), child: block.demo());
  }
}
