import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'dock.dart';
import 'icons.dart';
import 'theme.dart';

/// Where a tile, a quick card or a dock tab leads (Swift `PaddockWidgetBentoDestination`).
enum PwbDestination {
  laps,
  reflex,
  homeCards,
  pitcast,
  stats,
  glossary,
  education,
  widgetStudio,
  guide,
}

/// Shared state the pages and sheets read and change; the block owns it.
class PwbPagesState {
  int lapCount = 3;
  final savedWeekends = <String>{};
  String selectedCircuit = 'Harbor';
  bool latestStats = true;
  String expandedLesson = 'Find the apex';
  String selectedWidget = 'Lap count';
  final pinned = <String>[];
}

/// The actions of the arrangement the Customize page and the home-cards sheet offer.
class PwbArrangeActions {
  const PwbArrangeActions({
    required this.order,
    required this.editing,
    required this.move,
    required this.toggleArrange,
    required this.restoreOrder,
    required this.restoreGuide,
  });
  final List<int> Function() order;
  final bool Function() editing;
  final void Function(int id, int offset) move;
  final VoidCallback toggleArrange, restoreOrder, restoreGuide;
}

const _white = Color(0xFFFFFFFF);
final _secondary = rgb(0xEBEBF5, .6);
final _panel = rgb(0xFFFFFF, .08);

Widget _label(
  String text,
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
}) => Text(text, style: typeStyle(size, color ?? _white, weight: weight));

Widget _pill(String text, VoidCallback? onTap, {bool filled = true}) =>
    GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        button: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: filled ? _white : rgb(0xFFFFFF, .12),
            shape: const StadiumBorder(),
          ),
          child: _label(
            text,
            17,
            weight: FontWeight.w600,
            color: filled ? const Color(0xFF000000) : _white,
          ),
        ),
      ),
    );

Widget _panelRow(
  Widget child, {
  double radius = 16,
  EdgeInsets padding = const EdgeInsets.all(16),
}) => Container(
  padding: padding,
  decoration: ShapeDecoration(
    color: _panel,
    shape: RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    ),
  ),
  child: child,
);

/// A painted icon as a widget.
class PwbIconView extends StatelessWidget {
  const PwbIconView(
    this.icon, {
    super.key,
    this.size = 20,
    this.color = _white,
  });
  final PwbIcon icon;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size * 1.2,
    child: CustomPaint(painter: _IconPainter(icon, size, color)),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.size, this.color);
  final PwbIcon icon;
  final double size;
  final Color color;
  @override
  void paint(Canvas canvas, Size box) =>
      drawPwbIcon(canvas, icon, box.center(Offset.zero), size, color);
  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}

PwbIcon pwbWidgetIcon(String widget) => widget == 'Lap count'
    ? PwbIcon.walk
    : widget == 'Race weekend'
    ? PwbIcon.calendar
    : PwbIcon.route;

/// A plain switch (the app ships no Material/Cupertino controls).
class _Switch extends StatelessWidget {
  const _Switch(this.on, this.onChanged);
  final bool on;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => onChanged(!on),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 51,
      height: 31,
      padding: const EdgeInsets.all(2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: ShapeDecoration(
        color: on ? rgb(0x34C759) : rgb(0x787880, .32),
        shape: const StadiumBorder(),
      ),
      child: Container(
        width: 27,
        height: 27,
        decoration: const ShapeDecoration(color: _white, shape: CircleBorder()),
      ),
    ),
  );
}

/// The four secondary tabs of the dock (Calendar, Results, Circuits, Customize).
class PwbSecondaryPage extends StatefulWidget {
  const PwbSecondaryPage({
    super.key,
    required this.tab,
    required this.scale,
    required this.state,
    required this.arrange,
  });
  final PwbTab tab;
  final double scale;
  final PwbPagesState state;
  final PwbArrangeActions arrange;

  @override
  State<PwbSecondaryPage> createState() => _PwbSecondaryPageState();
}

class _PwbSecondaryPageState extends State<PwbSecondaryPage> {
  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final st = widget.state;
    final children = <Widget>[];
    switch (widget.tab) {
      case PwbTab.calendar:
        for (final venue in const ['Harbor Circuit', 'Juniper Park']) {
          children.add(
            _panelRow(
              radius: 18 * s,
              padding: EdgeInsets.all(16 * s),
              Row(
                children: [
                  Expanded(child: _label('$venue · Race weekend', 17)),
                  _Switch(st.savedWeekends.contains(venue), (on) {
                    setState(
                      () => on
                          ? st.savedWeekends.add(venue)
                          : st.savedWeekends.remove(venue),
                    );
                  }),
                ],
              ),
            ),
          );
        }
      case PwbTab.results:
        const racers = [
          ('Mira Chen', 42),
          ('Alex Vale', 38),
          ('Sam Ives', 34),
          ('Noah Reed', 29),
        ];
        for (var i = 0; i < racers.length; i++) {
          children.add(
            Container(
              constraints: BoxConstraints(minHeight: 58 * s),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: rgb(0xFFFFFF, .12), width: .5),
                ),
              ),
              child: Row(
                children: [
                  _label('${i + 1}', 17, color: _secondary),
                  const SizedBox(width: 8),
                  Expanded(child: _label(racers[i].$1, 17)),
                  _label('${racers[i].$2} pts', 17, color: _secondary),
                ],
              ),
            ),
          );
        }
      case PwbTab.circuits:
        for (final circuit in const ['Harbor', 'Juniper', 'Mesa']) {
          final selected = st.selectedCircuit == circuit;
          children.add(
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => st.selectedCircuit = circuit),
              child: Container(
                constraints: BoxConstraints(minHeight: 52 * s),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      height: 44,
                      child: CustomPaint(
                        painter: _CircuitPainter(circuit, selected),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _label(circuit, 17)),
                    if (selected)
                      const PwbIconView(PwbIcon.checkCircle, size: 20),
                  ],
                ),
              ),
            ),
          );
        }
        children.add(
          _label(
            '${st.selectedCircuit} Circuit · Local venue guide',
            17,
            color: _secondary,
          ),
        );
      case PwbTab.customize || PwbTab.home:
        children.add(PwbArrangeList(scale: s, arrange: widget.arrange));
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(24 * s, 28 * s, 24 * s, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(widget.tab.title, 30 * s, weight: FontWeight.bold),
          SizedBox(height: 18 * s),
          for (final c in children)
            Padding(
              padding: EdgeInsets.only(bottom: 12 * s),
              child: c,
            ),
        ],
      ),
    );
  }
}

class _CircuitPainter extends CustomPainter {
  _CircuitPainter(this.circuit, this.selected);
  final String circuit;
  final bool selected;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(4, size.height * .6);
    if (circuit == 'Mesa') {
      path
        ..lineTo(18, 5)
        ..lineTo(58, 9)
        ..lineTo(72, 30)
        ..lineTo(35, 40)
        ..close();
    } else {
      path
        ..cubicTo(6, 8, 25, 2, 40, 6)
        ..cubicTo(60, 8, 77, 12, 74, 28)
        ..cubicTo(55, 45, 15, 42, 4, size.height * .6);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3 : 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = selected ? rgb(0xFFCC00) : rgb(0xFFFFFF, .55),
    );
  }

  @override
  bool shouldRepaint(_CircuitPainter old) =>
      old.circuit != circuit || old.selected != selected;
}

/// "Quick card order" with Up/Down per card, Arrange/Done, Restore order and Restore guide.
class PwbArrangeList extends StatefulWidget {
  const PwbArrangeList({super.key, required this.scale, required this.arrange});
  final double scale;
  final PwbArrangeActions arrange;
  @override
  State<PwbArrangeList> createState() => _PwbArrangeListState();
}

class _PwbArrangeListState extends State<PwbArrangeList> {
  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final a = widget.arrange;
    void act(VoidCallback f) => setState(f);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('Quick card order', 17, weight: FontWeight.w600),
        for (final id in a.order())
          Padding(
            padding: EdgeInsets.only(top: 12 * s),
            child: _panelRow(
              radius: 16 * s,
              padding: EdgeInsets.symmetric(horizontal: 14 * s),
              Row(
                children: [
                  Expanded(child: _label(PwbTheme.cardNames[id], 17)),
                  _link('Up', () => act(() => a.move(id, -1))),
                  _link('Down', () => act(() => a.move(id, 1))),
                ],
              ),
            ),
          ),
        SizedBox(height: 12 * s),
        _pill(
          a.editing() ? 'Done' : 'Arrange cards',
          () => act(a.toggleArrange),
        ),
        SizedBox(height: 12 * s),
        _pill('Restore order', () => act(a.restoreOrder), filled: false),
        SizedBox(height: 12 * s),
        _pill('Restore guide', () => act(a.restoreGuide), filled: false),
      ],
    );
  }

  Widget _link(String text, VoidCallback onTap) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Semantics(
      button: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
        alignment: Alignment.center,
        child: _label(text, 17, color: rgb(0x0A84FF)),
      ),
    ),
  );
}

/// The sheet a tile opens (Swift `.sheet(item:)` with a NavigationStack): a title, Done, the content.
class PwbSheet extends StatefulWidget {
  const PwbSheet({
    super.key,
    required this.destination,
    required this.state,
    required this.arrange,
    required this.onDone,
  });
  final PwbDestination destination;
  final PwbPagesState state;
  final PwbArrangeActions arrange;
  final VoidCallback onDone;

  @override
  State<PwbSheet> createState() => _PwbSheetState();
}

class _PwbSheetState extends State<PwbSheet> {
  String _reaction = 'Ready';
  Timer? _reactionTimer;
  final _stopwatch = Stopwatch();

  @override
  void dispose() {
    _reactionTimer?.cancel();
    super.dispose();
  }

  String get _title => switch (widget.destination) {
    PwbDestination.widgetStudio => 'Widget Studio',
    PwbDestination.homeCards => 'Homecards',
    final d => d.name[0].toUpperCase() + d.name.substring(1),
  };

  void _reactionAction() {
    setState(() {
      if (_reaction.endsWith(' ms')) {
        _reaction = 'Ready';
      } else if (_reaction == 'Ready' || _reaction.startsWith('Too soon')) {
        _reaction = 'Get ready…';
        _reactionTimer?.cancel();
        _reactionTimer = Timer(const Duration(seconds: 3), () {
          if (!mounted) return;
          setState(() => _reaction = 'GO');
          _stopwatch
            ..reset()
            ..start();
        });
      } else if (_reaction == 'GO') {
        _reaction = '${_stopwatch.elapsedMilliseconds} ms';
      } else {
        _reactionTimer?.cancel();
        _reaction = 'Too soon. Try again';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    Widget body;
    switch (widget.destination) {
      case PwbDestination.laps:
        body = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _label('Every lap counts', 34, weight: FontWeight.bold),
              const SizedBox(height: 20),
              _label('This week: 18.4 km', 17),
              const SizedBox(height: 20),
              _label("Today's laps: ${st.lapCount}", 17),
              const SizedBox(height: 20),
              _pill('Log a lap', () => setState(() => st.lapCount++)),
            ],
          ),
        );
      case PwbDestination.reflex:
        final button = _reaction == 'Ready' || _reaction.startsWith('Too soon')
            ? 'Start test'
            : _reaction.endsWith(' ms')
            ? 'Try again'
            : 'Tap when ready';
        body = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _label(_reaction, 34, weight: FontWeight.bold),
              const SizedBox(height: 22),
              _pill(button, _reactionAction),
            ],
          ),
        );
      case PwbDestination.pitcast:
        body = _list('The weekend brief · Alex Vale / Sam Ives', const [
          'A cleaner first lap — Leave room before the first turn.',
          'Watch the weather — Coastal cloud can change quickly.',
          'One thing to notice — How the field settles after the restart.',
        ]);
      case PwbDestination.stats:
        body = Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  for (final latest in const [true, false])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => st.latestStats = latest),
                        child: Container(
                          height: 32,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(
                            color: st.latestStats == latest
                                ? rgb(0x636366)
                                : rgb(0x767680, .24),
                            shape: RoundedSuperellipseBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: _label(
                            latest ? 'Latest' : 'Season',
                            13,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _label(
                st.latestStats
                    ? 'Harbor · 8 laps · 42 points'
                    : 'Season · 64 laps · 286 points',
                22,
                weight: FontWeight.bold,
              ),
            ],
          ),
        );
      case PwbDestination.glossary:
        body = _list(null, const [
          'Apex — The innermost point of a corner\'s racing line.',
          'Braking point — The place where a driver begins slowing for a turn.',
          'Kerb — The raised painted edge beside the racing surface.',
          'Slipstream — Reduced air resistance behind another car.',
          'Sector — One timed section of a complete lap.',
          'Stint — A continuous run between pit stops.',
          'Undercut — Pitting earlier to gain time on fresher tyres.',
          'Warm-up lap — The preparation lap before the timed start.',
        ]);
      case PwbDestination.education:
        const copy = {
          'Find the apex':
              'Look through the corner and choose the inside point that leaves a clean exit.',
          'Leave room':
              'Keep a predictable lane when another car is already alongside.',
          'Read the weather':
              'Watch surface colour and wind before choosing a braking reference.',
        };
        body = ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final lesson in copy.keys)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(
                  () => st.expandedLesson = st.expandedLesson == lesson
                      ? ''
                      : lesson,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label(lesson, 17, weight: FontWeight.w600),
                      if (st.expandedLesson == lesson)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _label(copy[lesson]!, 17),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case PwbDestination.widgetStudio:
        final pinned = st.pinned.contains(st.selectedWidget);
        body = ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _label('Pin to your dashboard', 22, weight: FontWeight.bold),
            const SizedBox(height: 16),
            _label(
              'Choose a card for your Turn Nine dashboard.',
              17,
              color: _secondary,
            ),
            const SizedBox(height: 16),
            _panelRow(
              radius: 24,
              SizedBox(
                height: 128,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    PwbIconView(pwbWidgetIcon(st.selectedWidget), size: 42),
                    const SizedBox(height: 10),
                    _label(st.selectedWidget, 20, weight: FontWeight.bold),
                  ],
                ),
              ),
            ),
            for (final option in const ['Lap count', 'Race weekend', 'Circuit'])
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => st.selectedWidget = option),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      PwbIconView(pwbWidgetIcon(option)),
                      const SizedBox(width: 8),
                      Expanded(child: _label(option, 17)),
                      if (st.selectedWidget == option)
                        const PwbIconView(PwbIcon.checkCircle),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            _pill(
              pinned ? 'Pinned' : 'Pin to dashboard',
              pinned
                  ? null
                  : () => setState(() => st.pinned.add(st.selectedWidget)),
              filled: !pinned,
            ),
          ],
        );
      case PwbDestination.guide:
        body = _list(null, const [
          '1. Hold a quick card for a moment.',
          '2. Move it to a new slot.',
          '3. Release, then tap Done.',
        ]);
      case PwbDestination.homeCards:
        body = SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: PwbArrangeList(scale: 1, arrange: widget.arrange),
        );
    }
    return Container(
      decoration: ShapeDecoration(
        color: rgb(0x1C1C1E),
        shape: const RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(38)),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                _label(_title, 17, weight: FontWeight.w600),
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDone,
                    child: Semantics(
                      button: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        child: _label(
                          'Done',
                          17,
                          weight: FontWeight.w600,
                          color: rgb(0x0A84FF),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _list(String? header, List<String> rows) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (header != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _label(header, 13, color: _secondary),
        ),
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: _panelRow(radius: 10, _label(row, 17)),
        ),
    ],
  );
}
