/// Fixed sizes of the screen (Swift `MorphingTitleMenuMetrics`).
abstract final class MorphingTitleMenuMetrics {
  static const side = 30.0;

  /// From the safe area's top to the top of the title's box.
  static const headerTop = 40.0;
  static const titleSize = 46.0;

  /// The title's box; its baseline sits [baseline] from the top.
  static const titleBox = 54.0;
  static const baseline = 47.0;

  /// Anton's cap height at the title's size (OS/2 sCapHeight 1760 / 2048 em).
  static const capHeight = titleSize * 1760 / 2048;
  static const chevronGap = 7.0;
  static const chevronSize = 22.0;
  static const subtitleTop = 8.0;
  static const listTop = 44.0;
  static const episodeGap = 34.0;
  static const menuWidth = 164.0;
  static const menuInset = 7.0;
  static const menuRow = 44.0;
  static const menuRadius = 22.0;
  static const menuX = side - 12;
  static const menuGap = 6.0;
}

class MorphingTitleMenuEpisode {
  const MorphingTitleMenuEpisode({
    required this.show,
    required this.when,
    required this.title,
    required this.length,
    this.progress,
    this.playing = false,
    required this.art,
    required this.mark,
  });

  final String show, when, title;

  /// What the play button says after its verb: time left or the whole length.
  final String length;

  /// How far it has been listened to, when it has been started.
  final double? progress;
  final bool playing;

  /// The cover's two colours (0xRRGGBB) and its initial.
  final List<int> art;
  final String mark;
}

class MorphingTitleMenuPage {
  const MorphingTitleMenuPage({
    required this.title,
    required this.label,
    required this.subtitle,
    required this.episodes,
  });

  /// The word in the title.
  final String title;

  /// Its row in the popover.
  final String label;
  final String subtitle;
  final List<MorphingTitleMenuEpisode> episodes;

  static const pixelHours = [0x1F2A44, 0x3B5BDB];
  static const studioNotes = [0xF59F00, 0xF76707];
  static const longBuild = [0x2B8A3E, 0x94D82D];
  static const fieldwork = [0xC2255C, 0xF783AC];

  static const samples = [
    MorphingTitleMenuPage(
      title: 'Queue',
      label: 'Queue',
      subtitle: 'Fri 4 Apr',
      episodes: [
        MorphingTitleMenuEpisode(
          show: 'Pixel Hours',
          when: '2d ago',
          title: 'Designing on expert mode',
          length: '5m',
          progress: .42,
          playing: true,
          art: pixelHours,
          mark: 'P',
        ),
        MorphingTitleMenuEpisode(
          show: 'Studio Notes',
          when: '4d ago',
          title: 'Why every tool ends up a canvas',
          length: '48m',
          art: studioNotes,
          mark: 'S',
        ),
        MorphingTitleMenuEpisode(
          show: 'The Long Build',
          when: '1w ago',
          title: 'Shipping the boring parts first',
          length: '1h 12m',
          art: longBuild,
          mark: 'L',
        ),
      ],
    ),
    MorphingTitleMenuPage(
      title: 'Faves',
      label: 'Favorites',
      subtitle: '2 Episodes',
      episodes: [
        MorphingTitleMenuEpisode(
          show: 'Fieldwork FM',
          when: 'Jul 11, 2024',
          title: 'Building product at Lumen: craft, metrics and taste',
          length: '2h 35m',
          art: fieldwork,
          mark: 'F',
        ),
        MorphingTitleMenuEpisode(
          show: 'Studio Notes',
          when: 'Mar 3, 2025',
          title: 'Small teams, sharp tools',
          length: '54m',
          art: studioNotes,
          mark: 'S',
        ),
      ],
    ),
  ];
}
