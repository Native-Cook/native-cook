// People in the channel and the text model of the composer (Swift's MentionAutocompleteData).
//
// The composer's text is plain text plus "chips": ranges of it that are a mention of a person.
// Everything here is plain Dart shared by the loop's script and by a person's typing.

class MentionPerson {
  const MentionPerson(
    this.id,
    this.first,
    this.last,
    this.role,
    this.colors, {
    required this.online,
  });

  final String id, first, last, role;

  /// Three-stop gradient of the avatar disc.
  final List<int> colors;
  final bool online;

  String get fullName => '$first $last';
  String get mention => '@$fullName';
  String get initials => '${first[0]}${last[0]}';
}

abstract final class MentionData {
  /// Ordered by who spoke last in the channel: an empty query lists them in this order.
  static const people = [
    MentionPerson('theo', 'Theo', 'Lindqvist', 'Design', [
      0xC3CB86,
      0x97A356,
      0x727E3A,
    ], online: true),
    MentionPerson('priya', 'Priya', 'Raman', 'Product', [
      0xD1A6C9,
      0xA9739F,
      0x83507D,
    ], online: true),
    MentionPerson('maya', 'Maya', 'Okafor', 'Copy lead', [
      0xF3A882,
      0xE07A5C,
      0xC4573F,
    ], online: true),
    MentionPerson('jonah', 'Jonah', 'Weiss', 'Marketing', [
      0xF2C978,
      0xDBA545,
      0xB88228,
    ], online: false),
    MentionPerson('marcus', 'Marcus', 'Bell', 'Engineering', [
      0x8CC0D1,
      0x5797AD,
      0x3A768C,
    ], online: true),
    MentionPerson('mayra', 'Mayra', 'Diaz', 'Support', [
      0xA6CDAF,
      0x76AA84,
      0x548A63,
    ], online: false),
  ];

  static const you = MentionPerson('you', 'Sam', 'Ito', 'You', [
    0x8E95A3,
    0x666D7C,
    0x4A505E,
  ], online: true);

  static const maxRows = 4;

  /// First names that start with the query, then last names, then names containing it.
  static List<int> rank(String query) {
    final q = query.toLowerCase();
    if (q.isEmpty) {
      return [for (var i = 0; i < maxRows && i < people.length; i++) i];
    }
    final first = <int>[], last = <int>[], rest = <int>[];
    for (var i = 0; i < people.length; i++) {
      final p = people[i];
      if (p.first.toLowerCase().startsWith(q)) {
        first.add(i);
      } else if (p.last.toLowerCase().startsWith(q)) {
        last.add(i);
      } else if (p.fullName.toLowerCase().contains(q)) {
        rest.add(i);
      }
    }
    return [...first, ...last, ...rest].take(maxRows).toList();
  }

  /// The stretch of the person's full name that the query matched (character offsets).
  static (int, int)? matchRange(MentionPerson p, String query) {
    final q = query.toLowerCase();
    if (q.isEmpty) return null;
    final name = p.fullName.toLowerCase();
    if (name.startsWith(q)) return (0, q.length);
    final lastAt = p.first.length + 1;
    if (name.substring(lastAt).startsWith(q))
      return (lastAt, lastAt + q.length);
    final a = name.indexOf(q);
    if (a < 0) return null;
    return (a, a + q.length);
  }
}

class MentionChip {
  const MentionChip(this.start, this.len, this.person);
  final int start, len, person;

  @override
  bool operator ==(Object other) =>
      other is MentionChip &&
      other.start == start &&
      other.len == len &&
      other.person == person;

  @override
  int get hashCode => Object.hash(start, len, person);
}

/// One run of the composer's text: plain ([chip] < 0) or a chip's name.
typedef MentionRun = ({String text, int chip});

sealed class MentionEdit {}

/// A normal edit: the new doc and where the caret ended up.
class MentionTextEdit extends MentionEdit {
  MentionTextEdit(this.doc, this.caret);
  final MentionDoc doc;
  final int caret;
}

/// Backspace reached a chip: select it (first press).
class MentionSelectEdit extends MentionEdit {
  MentionSelectEdit(this.chip);
  final int chip;
}

/// Backspace on a selected chip breaks it into plain text.
class MentionBreakEdit extends MentionEdit {
  MentionBreakEdit(this.chip, this.doc);
  final int chip;
  final MentionDoc doc;
}

class MentionDoc {
  const MentionDoc(this.text, this.chips, this.selected);

  final String text;
  final List<MentionChip> chips;

  /// Index into chips of the chip a first Backspace selected, or -1.
  final int selected;

  static const empty = MentionDoc('', [], -1);

  MentionDoc copyWith({String? text, int? selected}) =>
      MentionDoc(text ?? this.text, chips, selected ?? this.selected);

  @override
  bool operator ==(Object other) {
    if (other is! MentionDoc ||
        other.text != text ||
        other.selected != selected ||
        other.chips.length != chips.length) {
      return false;
    }
    for (var i = 0; i < chips.length; i++) {
      if (other.chips[i] != chips[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(text, selected, Object.hashAll(chips));

  /// Text by character offsets (the composer's text is plain ASCII plus what a person types).
  String slice(int a, int b) {
    final n = text.length;
    final lo = a.clamp(0, n), hi = b.clamp(lo, n);
    return text.substring(lo, hi);
  }

  int get count => text.length;

  /// Plain and chip runs, in order, for drawing.
  List<MentionRun> get runs {
    final out = <MentionRun>[];
    var at = 0;
    for (var i = 0; i < chips.length; i++) {
      final c = chips[i];
      if (c.start > at) out.add((text: slice(at, c.start), chip: -1));
      out.add((text: slice(c.start, c.start + c.len), chip: i));
      at = c.start + c.len;
    }
    if (at < count) out.add((text: slice(at, count), chip: -1));
    return out;
  }

  /// The doc up to offset n (chips that end before it).
  MentionDoc prefix(int n) => MentionDoc(slice(0, n), [
    for (final c in chips)
      if (c.start + c.len <= n) c,
  ], -1);

  static bool _letter(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

  /// The mention being typed before the caret: where its "@" is and what follows it, or null.
  ({int at, String query})? activeQuery(int caret) {
    final chars = slice(0, caret);
    var i = chars.length;
    while (i > 0 && _letter(chars.codeUnitAt(i - 1))) {
      i--;
    }
    if (i == 0 || chars[i - 1] != '@') return null;
    final at = i - 1;
    if (at > 0 && chars[at - 1].trim().isNotEmpty) return null;
    if (chips.any((c) => at >= c.start && at < c.start + c.len)) return null;
    return (at: at, query: chars.substring(i));
  }

  /// Interprets a change of the input's plain text against the doc.
  MentionEdit apply(String next) {
    final prev = text, nx = next;
    var p = 0;
    while (p < prev.length &&
        p < nx.length &&
        prev.codeUnitAt(p) == nx.codeUnitAt(p)) {
      p++;
    }
    var ep = prev.length, en = nx.length;
    while (ep > p &&
        en > p &&
        prev.codeUnitAt(ep - 1) == nx.codeUnitAt(en - 1)) {
      ep--;
      en--;
    }
    final delta = en - ep;
    final pureDelete = en == p && ep > p;
    final hit = chips.indexWhere((c) => c.start < ep && c.start + c.len > p);
    if (hit >= 0 && pureDelete) {
      if (selected != hit) return MentionSelectEdit(hit);
      return MentionBreakEdit(
        hit,
        MentionDoc(text, [...chips]..removeAt(hit), -1),
      );
    }
    final out = <MentionChip>[];
    for (final c in chips) {
      if (c.start + c.len <= p) {
        out.add(c);
      } else if (c.start >= ep) {
        out.add(MentionChip(c.start + delta, c.len, c.person));
      }
      // A chip the edit overlapped is no longer a mention.
    }
    return MentionTextEdit(MentionDoc(next, out, -1), en);
  }

  /// Replaces the typed "@query" (from [at] to the caret) with a chip for the person, and a space.
  ({MentionDoc doc, int chip, int caret}) insertMention(
    int at,
    int caret,
    int person,
  ) {
    final label = MentionData.people[person].mention;
    final newText = '${slice(0, at)}$label ${slice(caret, count)}';
    final delta = label.length + 1 - (caret - at);
    final out = <MentionChip>[];
    var index = 0;
    for (final c in chips) {
      if (c.start < at) {
        out.add(c);
        index++;
      } else {
        out.add(MentionChip(c.start + delta, c.len, c.person));
      }
    }
    out.insert(index, MentionChip(at, label.length, person));
    return (
      doc: MentionDoc(newText, out, -1),
      chip: index,
      caret: at + label.length + 1,
    );
  }
}
