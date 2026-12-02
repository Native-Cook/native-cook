import 'dart:ui';

const ink = Color(0xFF111111);
const toolInk = Color(0xFF2B2B33);
const white = Color(0xFFFFFFFF);

// Icons, as outlines in a 20 pt box (the model's mark in 16 pt, the badge's cross in 10 pt).
final markIcon = _path(
  'M8 2.5 L8 13.5 M3.24 5.25 L12.76 10.75 M3.24 10.75 L12.76 5.25',
);
final xIcon = _path('M3 3 L7 7 M7 3 L3 7');
final plusIcon = _path('M10 4.5 L10 15.5 M4.5 10 L15.5 10');
final arrowIcon = _path('M10 15.5 L10 4.5 M5.5 9 L10 4.5 L14.5 9');
final _bulbIcon = _path(
  'M7 12.3 C5.28 11.01 4.58 8.76 5.26 6.72 C5.94 4.68 7.85 3.3 10 3.3 C12.15 3.3 14.06 4.68 14.74 6.72 '
  'C15.42 8.76 14.72 11.01 13 12.3 L13 14.5 L7 14.5 Z M8.25 17 L11.75 17',
);
final _scopeIcon = _path(
  'M3.6 10.2 L11.6 6 L13.1 8.9 L5.1 13.1 Z M11.6 6 L15 4.2 L16.5 7.1 L13.1 8.9 M8.4 11.6 L6 17 M8.4 11.6 L11 17',
);
final _globeIcon = _path(
  'M16.5 10 C16.5 13.59 13.59 16.5 10 16.5 C6.41 16.5 3.5 13.59 3.5 10 C3.5 6.41 6.41 3.5 10 3.5 C13.59 3.5 16.5 6.41 16.5 10 Z '
  'M3.5 10 L16.5 10 M10 3.5 C7.4 5.5 7.4 14.5 10 16.5 M10 3.5 C12.6 5.5 12.6 14.5 10 16.5',
);
final _targetIcon = _path(
  'M16.5 10 C16.5 13.59 13.59 16.5 10 16.5 C6.41 16.5 3.5 13.59 3.5 10 C3.5 6.41 6.41 3.5 10 3.5 C13.59 3.5 16.5 6.41 16.5 10 Z '
  'M12.5 10 C12.5 11.38 11.38 12.5 10 12.5 C8.62 12.5 7.5 11.38 7.5 10 C7.5 8.62 8.62 7.5 10 7.5 C11.38 7.5 12.5 8.62 12.5 10 Z',
);
final _micIcon = _path(
  'M10 2.5 C11.38 2.5 12.5 3.62 12.5 5 L12.5 9.5 C12.5 10.88 11.38 12 10 12 C8.62 12 7.5 10.88 7.5 9.5 L7.5 5 '
  'C7.5 3.62 8.62 2.5 10 2.5 Z M5 9.5 C5 12.26 7.24 14.5 10 14.5 C12.76 14.5 15 12.26 15 9.5 M10 14.5 L10 17.5',
);
final wandIcon = _path(
  'M3.5 16.5 L13.5 6.5 M15.5 2.5 L15.5 5.5 M14 4 L17 4 M16.75 10 L16.75 12.5 M15.5 11.25 L18 11.25 M8 2.75 L8 5.25 M6.75 4 L9.25 4',
);
final slidersIcon = _path(
  'M3.5 6.5 L10.5 6.5 M14.5 6.5 L16.5 6.5 M3.5 13.5 L5.5 13.5 M9.5 13.5 L16.5 13.5 '
  'M14.5 6.5 C14.5 7.6 13.6 8.5 12.5 8.5 C11.4 8.5 10.5 7.6 10.5 6.5 C10.5 5.4 11.4 4.5 12.5 4.5 C13.6 4.5 14.5 5.4 14.5 6.5 Z '
  'M9.5 13.5 C9.5 14.6 8.6 15.5 7.5 15.5 C6.4 15.5 5.5 14.6 5.5 13.5 C5.5 12.4 6.4 11.5 7.5 11.5 C8.6 11.5 9.5 12.4 9.5 13.5 Z',
);
final clockIcon = _path(
  'M16.5 10 C16.5 13.59 13.59 16.5 10 16.5 C6.41 16.5 3.5 13.59 3.5 10 C3.5 6.41 6.41 3.5 10 3.5 C13.59 3.5 16.5 6.41 16.5 10 Z '
  'M10 6.5 L10 10 L12.5 11.5',
);

/// The bottom row's bare icons by their `onTool` name.
final rowIcons = {
  'ideas': _bulbIcon,
  'explore': _scopeIcon,
  'web': _globeIcon,
  'focus': _targetIcon,
  'mic': _micIcon,
};

/// Builds a path from the part of SVG path data the icons use: absolute M, L, C and Z.
Path _path(String data) {
  final path = Path();
  final tokens = data.trim().split(RegExp(r'\s+'));
  var i = 0, command = 'M';
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final token = tokens[i];
    if (RegExp(r'^[A-Za-z]').hasMatch(token)) {
      command = token[0];
      if (token.length > 1) {
        tokens[i] = token.substring(1);
      } else {
        i++;
      }
      if (command == 'Z') {
        path.close();
        continue;
      }
    }
    switch (command) {
      case 'M':
        path.moveTo(next(), next());
        command = 'L';
      case 'L':
        path.lineTo(next(), next());
      case 'C':
        path.cubicTo(next(), next(), next(), next(), next(), next());
      default:
        i++;
    }
  }
  return path;
}
