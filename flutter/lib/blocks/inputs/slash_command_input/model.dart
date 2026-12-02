import 'dart:math' as math;

/// Layout and timing (Swift's `Metrics`).
abstract final class SlashCommandInputMetrics {
  static const width = 350.0;
  static const composerHeight = 116.0;
  static const height = 392.0;
  static const radius = 28.0;
  static const inset = 22.0;
  static const fontSize = 18.0;
  static const textY = 35.0;
  static const tokenHeight = 27.0;
  static const tokenPad = 5.0;

  static const maxChips = 3;
  static const chipInset = 18.0;
  static const chipY = 66.0;
  static const chipHeight = 34.0;
  static const chipGap = 8.0;

  static const maxRows = 12;
  static const menuY = 56.0;
  static const menuWidth = 196.0;
  static const menuPad = 8.0;
  static const rowHeight = 30.0;
  static const rowInset = 18.0;
  static const headerHeight = 26.0;
  static const dividerHeight = 13.0;
  static const rowFade = .14;
  static const rowStagger = .03;

  static const flyTime = .42;
  static const blink = 1.1;

  static const loop = 9.6;
  static const resume = 3.0;
}

typedef _K = SlashCommandInputMetrics;

enum _Act { type, move, choose, clear }

class _Step {
  const _Step(this.t, this.act, [this.letter = '', this.by = 0]);
  final double t;
  final _Act act;
  final String letter;
  final int by;
}

const _typingRhythm = [.09, .07, .11, .06, .13, .08, .06, .1, .07, .12];

/// The autoPlay loop: type up to the slash, walk the highlight down, filter the list and step back
/// up to a context and pick it, then type a second slash, filter to a skill and pick that, and clear.
final List<_Step> _script = () {
  List<_Step> typing(String s, double start) {
    var t = start;
    final out = <_Step>[];
    for (var i = 0; i < s.length; i++) {
      out.add(_Step(t, _Act.type, s[i]));
      t += _typingRhythm[i % _typingRhythm.length] + (s[i] == ' ' ? .08 : 0);
    }
    return out;
  }

  return [
    ...typing('I need help with /', .8),
    const _Step(3.0, _Act.move, '', 1),
    const _Step(3.25, _Act.move, '', 1),
    ...typing('de', 3.7),
    const _Step(4.25, _Act.move, '', -1),
    const _Step(4.7, _Act.choose),
    ...typing('/cr', 5.5),
    const _Step(6.6, _Act.choose),
    const _Step(8.3, _Act.clear),
  ];
}();

/// A value that follows its target like a spring (mass 1, stiffness omega², damping 2·zeta·omega).
class SlashCommandChase {
  SlashCommandChase(this.x);
  double x;
  double v = 0;

  void reset(double to) {
    x = to;
    v = 0;
  }

  void step(double target, double omega, double zeta, double dt) {
    v += (omega * omega * (target - x) - 2 * zeta * omega * v) * dt;
    x += v * dt;
  }
}

/// Moves `x` towards `target`, covering the same share of the distance in the same time at any rate.
double slashApproach(double x, double target, double rate, double dt) =>
    x + (target - x) * (1 - math.exp(-rate * dt));

/// How far a spring released `t` seconds ago has come from 0 to 1, overshoot included.
double slashSettle(double t, double omega, double zeta) {
  if (t <= 0) return 0;
  final damped = omega * math.sqrt(1 - zeta * zeta);
  return 1 -
      math.exp(-zeta * omega * t) *
          (math.cos(damped * t) + zeta * omega / damped * math.sin(damped * t));
}

/// About how wide a chip is for its label: enough to aim the flying name at the next free place.
double slashChipWidth(String label) => 58 + 8.3 * label.length;

/// The parsed text: what comes before the token being typed, the token, and the chosen skills.
class SlashParsed {
  String prefix = '';
  String? token;
  final skillsBefore = <String>[];
  final skillsToken = <String>[];
}

/// Everything the component keeps: the text, the chips, the menu and everything that eases after
/// them (Swift's `Simulation`, with the text and chips the view held). Stepped once a frame.
class SlashCommandInputModel {
  SlashCommandInputModel({
    required this.contexts,
    required this.contextCommands,
    required this.skillCommands,
    required this.measure,
  }) : commands = [...contextCommands, ...skillCommands] {
    chips.addAll(contexts.take(_K.maxChips));
    final n = math.min(commands.length, _K.maxRows);
    rows = List.filled(n, 1.0);
    rowY = List.filled(n, 0.0);
    matches = List.filled(n, true);
  }

  final List<String> contexts, contextCommands, skillCommands, commands;
  final double Function(String) measure;

  String text = '';
  final chips = <String>[];
  bool still = false; // Reduce Motion

  double time = 0, clock = 0;
  int step = 0;
  bool looping = false;
  double hold = 0;
  bool scripted = false;
  double lastEdit = -10;

  bool open = false;
  double openAt = 0;
  double menuX = 0;
  int highlight = 0;
  bool clearing = false;
  final bornAt = List.filled(_K.maxChips, -10.0);
  double flyAt = -10;
  String flyLabel = '';
  double flyFromX = 0, flyFromY = 0, flyToX = 0, flyToY = 0;

  final menu = SlashCommandChase(0);
  final box = SlashCommandChase(1);
  double tint = 1, fade = 1;
  late final List<double> rows;
  final headers = [1.0, 1.0];
  double divider = 1;
  final bar = SlashCommandChase(0);
  double barAlpha = 0;
  late final List<double> rowY;
  final headerY = [0.0, 0.0];
  double dividerY = 0, height = 0;

  /// Set by the frame from the text; read by painting and touch.
  late final List<bool> matches;
  final parsed = SlashParsed();
  int get split => math.min(contextCommands.length, _K.maxRows);

  /// Called when the model changes the text by itself (typing, choosing, clearing).
  void Function()? onText;
  void Function(String)? onCommand;

  void touch() => hold = _K.resume;

  void parse() {
    final p = parsed
      ..prefix = text
      ..token = null;
    p.skillsBefore.clear();
    p.skillsToken.clear();
    final words = text.split(' ');
    final before = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.startsWith('/')) {
        if (i == words.length - 1) {
          p
            ..prefix = before.toString()
            ..token = word;
        } else if (skillCommands.contains(word.substring(1))) {
          p.skillsBefore.add(before.toString());
          p.skillsToken.add(word);
        }
      }
      before
        ..write(word)
        ..write(' ');
    }
    final query = (p.token ?? '/').substring(1).toLowerCase();
    for (var i = 0; i < matches.length; i++) {
      matches[i] = query.isEmpty || commands[i].toLowerCase().contains(query);
    }
  }

  /// Left edge of the menu: it hangs from the token, but never leaves the composer.
  double menuLeft(String prefix) =>
      math.min(_K.inset + measure(prefix) - 6, _K.width - _K.menuWidth - 8);

  void move(int by) {
    final shown = <int>[
      for (var i = 0; i < matches.length; i++)
        if (matches[i]) i,
    ];
    final at = shown.indexOf(highlight);
    if (at < 0) return;
    highlight = shown[math.min(math.max(at + by, 0), shown.length - 1)];
  }

  int _firstMatch() {
    final i = matches.indexOf(true);
    return i < 0 ? 0 : i;
  }

  /// One frame: the script, then the menu and everything that follows it.
  void advance(double rawDt, {required bool focused}) {
    final dt = math.min(rawDt, .064);
    if (dt <= 0) return;
    time += dt;
    parse();
    final engaged =
        focused ||
        (!scripted && (text.isNotEmpty || chips.length > contexts.length));
    var reset = false, choose = false;
    final typed = StringBuffer();

    if (engaged) hold = _K.resume;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        clock = 0;
        step = 0;
        reset = true;
      }
    } else if (looping) {
      clock += dt;
      if (clock >= _K.loop) {
        clock -= _K.loop;
        step = 0;
      }
      while (step < _script.length && clock >= _script[step].t) {
        final s = _script[step];
        switch (s.act) {
          case _Act.type:
            typed.write(s.letter);
          case _Act.move:
            move(s.by);
          case _Act.choose:
            choose = true;
          case _Act.clear:
            clearing = true;
        }
        step++;
      }
    }

    final isOpen = parsed.token != null;
    final sp = split;
    var first = false, second = false;
    for (var i = 0; i < matches.length; i++) {
      if (!matches[i]) continue;
      if (i < sp) {
        first = true;
      } else {
        second = true;
      }
    }
    if (isOpen && !open) {
      openAt = time;
      box.reset(still ? 1 : .5);
      highlight = _firstMatch();
      for (var i = 0; i < matches.length; i++) {
        rows[i] = matches[i] ? 1 : 0;
      }
      headers[0] = first ? 1 : 0;
      headers[1] = second ? 1 : 0;
      divider = first && second ? 1 : 0;
    }
    open = isOpen;
    if (isOpen) menuX = menuLeft(parsed.prefix);
    if (isOpen &&
        !(highlight >= 0 && highlight < matches.length && matches[highlight])) {
      highlight = _firstMatch();
    }
    if (clearing && fade < .03) {
      clearing = false;
      reset = true;
    }

    if (still) {
      menu.x = slashApproach(menu.x, isOpen ? 1 : 0, 14, dt);
    } else {
      menu.step(isOpen ? 1 : 0, 20, .65, dt);
    }
    box.step(1, 26, .45, dt);
    tint = slashApproach(tint, 1, 9, dt);
    fade = slashApproach(fade, clearing ? 0 : 1, 12, dt);

    if (isOpen) {
      for (var i = 0; i < matches.length; i++) {
        rows[i] = slashApproach(rows[i], matches[i] ? 1 : 0, 16, dt);
      }
      headers[0] = slashApproach(headers[0], first ? 1 : 0, 16, dt);
      headers[1] = slashApproach(headers[1], second ? 1 : 0, 16, dt);
      divider = slashApproach(divider, first && second ? 1 : 0, 16, dt);
    }
    var y = _K.menuPad;
    for (var i = 0; i < matches.length; i++) {
      if (i == 0 || i == sp) {
        if (i == sp) {
          dividerY = y;
          y += _K.dividerHeight * divider;
        }
        headerY[i == 0 ? 0 : 1] = y;
        y += _K.headerHeight * headers[i == 0 ? 0 : 1];
      }
      rowY[i] = y;
      y += _K.rowHeight * rows[i];
    }
    height = y + _K.menuPad;

    final target = highlight >= 0 && highlight < matches.length
        ? rowY[highlight]
        : 0.0;
    if (!isOpen || still || barAlpha < .05) {
      bar.reset(target);
    } else {
      bar.step(target, 24, .8, dt);
    }
    barAlpha = slashApproach(
      barAlpha,
      isOpen && (first || second) ? 1 : 0,
      14,
      dt,
    );

    // What the frame decided, applied after it (Swift's `drain`).
    if (typed.isNotEmpty) {
      text += typed.toString();
      scripted = true;
      lastEdit = time;
      onText?.call();
    }
    if (choose) this.choose(highlight, byUser: false);
    if (reset) this.reset();
  }

  void choose(int index, {required bool byUser}) {
    parse();
    if (parsed.token == null || index < 0 || index >= commands.length) return;
    final name = commands[index];
    if (index < contextCommands.length) {
      // The row holds what fits: the oldest chosen context makes room for a new one.
      double widthWith(List<String> kept) {
        var w = slashChipWidth(name);
        for (final c in kept) {
          w += slashChipWidth(c) + _K.chipGap;
        }
        return w;
      }

      while (chips.length > contexts.length &&
          widthWith(chips) > _K.width - _K.chipInset * 2) {
        chips.removeAt(contexts.length);
        bornAt
          ..removeAt(contexts.length)
          ..add(-10);
      }
      if (chips.length >= _K.maxChips) return;
      text = parsed.prefix;
      var slot = _K.chipInset;
      for (final c in chips) {
        slot += slashChipWidth(c) + _K.chipGap;
      }
      flyLabel = name;
      flyFromX = menuX + _K.rowInset;
      flyFromY = _K.menuY + rowY[index] + _K.rowHeight / 2;
      flyToX = slot + 34;
      flyToY = _K.chipY + _K.chipHeight / 2;
      flyAt = time;
      bornAt[chips.length] = time + (still ? 0 : _K.flyTime * .75);
      chips.add(name);
    } else {
      text = '${parsed.prefix}/$name ';
      tint = 0;
    }
    lastEdit = time;
    if (byUser) {
      scripted = false;
      onCommand?.call(name);
    }
    onText?.call();
  }

  void remove(int index) {
    if (index < 0 || index >= chips.length) return;
    chips.removeAt(index);
    bornAt
      ..removeAt(index)
      ..add(-10);
  }

  void reset() {
    text = '';
    chips
      ..clear()
      ..addAll(contexts.take(_K.maxChips));
    scripted = false;
    clearing = false;
    for (var i = 0; i < bornAt.length; i++) {
      bornAt[i] = -10;
    }
    onText?.call();
  }

  /// The text was edited by hand.
  void edited(String value) {
    if (value == text) return;
    text = value;
    scripted = false;
    lastEdit = time;
  }
}
