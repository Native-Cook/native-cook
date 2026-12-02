import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Every colour, size and baseline of Paddock Widget Bento (Swift `PaddockWidgetBentoTheme`), in
/// points on a 402-wide screen; the block scales them by width / 402. Text is placed by its baseline.
abstract final class PwbTheme {
  static const referenceWidth = 402.0;

  // Colours.
  static final violet = rgb(0x3221FC);
  static final orange = rgb(0xFE3F03);
  static final yellow = rgb(0xFFDA26);
  static final cream = rgb(0xF2EEDF);
  static final statsGlow = rgb(0x2A2828);
  static final statsShade = rgb(0x141215);
  static final green = rgb(0x05D082);
  static final blue = rgb(0x3E9DFF);
  static final red = rgb(0xF71A21);
  static final rose = rgb(0xFD7978);
  static final guideYellow = rgb(0xFCFE1F);
  static final micInk = rgb(0xFFC4B2);
  static final creamInk = rgb(0xF2EEDF);
  static final bannerShade = rgb(0x6E0006, .92);
  static final bannerGlow = rgb(0xC40812, .62);
  static final bannerClear = rgb(0xDC141C, .38);
  static final bannerTrail = rgb(0xA70009);
  static final statsTrail = rgb(0x464244);
  static final ink75White = rgb(0xFFFFFF, .75);
  static final ink55Black = rgb(0x000000, .55);
  static final closeFill = rgb(0x000000, .5);
  static final sealStroke = rgb(0xF71A21, .18);
  static final stickerBack = rgb(0xF6ECE8);
  static final stickerFold = rgb(0xC4ACA8);
  static final stickerShadow = rgb(0x3C0004, .42);
  static final dockGlassTint = rgb(0x1E080A, .18);
  static final dockFallback = rgb(0x1C1416, .62);
  static final dockStroke = rgb(0xFFFFFF, .22);
  static final dockLens = rgb(0xFFFFFF, .20);
  static final dockLensStroke = rgb(0xFFFFFF, .38);
  static final dockIcon = rgb(0xFFFFFF, .94);
  static final dockIconActive = rgb(0xFFE2E0);
  static final panel10 = rgb(0xFFFFFF, .10);
  static final pinnedLabel = rgb(0xEBEBF5, .6);
  static final glueGhost = rgb(0xFFFFFF, .1);

  /// Smear colours by tile index (`PwbTile`).
  static final tileColors = [
    violet,
    orange,
    yellow,
    cream,
    statsTrail,
    green,
    blue,
    red,
    guideYellow,
    bannerTrail,
  ];
  static final quickColors = [violet, orange, yellow];

  // Space.
  static const screenInset = 10.0,
      tileInset = 16.0,
      tileTextAfterMark = 60.5,
      tileMarkCenter = 31.0;
  static const pitcastInset = 14.5,
      pitcastArrowInset = 12.5,
      statsTextX = 85.3,
      statsCaptionX = 21.3;
  static const heroFirstX = 15.7,
      heroSecondX = 58.4,
      guideInset = 14.3,
      guideCloseInset = 12.7;
  static const bannerPad = 20.0, bannerTop = 28.0, bannerGap = 8.0;
  static const dockPad = 7.0,
      dockLensInset = 5.0,
      handleTrailing = 14.0,
      pinnedGap = 8.0,
      pinnedInset = 18.0;

  // Layout.
  static const quick = Rect.fromLTWH(10, 54.5, 186, 62);
  static const pitcast = Rect.fromLTWH(206, 54.5, 186, 210);
  static const mic = 50.0, arrow = 18.5, glyphRow = 179.8, glyph = 20.0;
  static const glyphX = [25.7, 62.0, 99.0];
  static const stats = Rect.fromLTWH(10, 276.5, 382, 144);
  static const statsArt = Rect.fromLTWH(254, 15, 106, 110);
  static const statsIcon = Rect.fromLTWH(25, 27.5, 41, 51);
  static const glossary = Rect.fromLTWH(10, 432.5, 186, 62);
  static const education = Rect.fromLTWH(206, 432.5, 186, 62);
  static const hero = Rect.fromLTWH(10, 506.5, 382, 128);
  static const sealSize = 40.5, sealCenterX = 33.0, sealCenterY = 91.2;
  static const guide = Rect.fromLTWH(10, 646.5, 382, 110);
  static const closeSize = 18.5, closeCenterY = 21.5;
  static const banner = Rect.fromLTWH(10, 768.5, 382, 170);
  static const gridHeight = 938.5;
  static const eyebrowBase = 25.8, titleBase = 44.8;
  static const violetBase = [32.0, 47.5];
  static const violetX = 71.7;
  static const pitcastTitle = 106.8,
      pitcastSubtitle = 131.4,
      pitcastNames = 152.5;
  static const statsEyebrow = 18.3, statsWord = 54.8;
  static const caption = [123.4, 138.2];
  static const heroFirst = 54.0, heroSecond = 108.8;
  static const guideTitle = 46.8;
  static const guideHelper = [70.7, 87.9];
  static const badgeWidth = 47.5,
      badgeHeight = 28.5,
      badgeCenterX = 38.5,
      badgeStroke = 2.5;
  static const chipWidth = 30.0, chipHeight = 19.0, chipTrailing = 14.7;
  static const doneWidth = 72.0,
      doneCenterX = 317.0,
      doneCenterY = 85.5,
      doneHeight = 44.0;
  static const pinnedTop = 950.5, pinnedHeight = 64.0, pinnedPitch = 72.0;
  static const contentHeight = 950.5,
      contentMinHeight = 1010.0,
      bottomClearance = 118.0;
  static const dockWidth = 358.0, dockHeight = 62.0, dockBottom = 22.0;
  static const lensWidth = 74.0, lensHeight = 52.0;
  static const touchSurface = Rect.fromLTWH(10, 54.5, 186, 210);
  static const pickRadius = 38.0;
  static const peelSpot = Rect.fromLTWH(250, 46, 132, 82);

  // Radii.
  static const rQuick = 31.0,
      rCard = 28.0,
      rMic = 13.5,
      rChip = 5.5,
      rPinned = 22.0,
      rDock = 31.0,
      rLens = 26.0;

  // Type sizes.
  static const eyebrow = 12.5,
      eyebrowTracking = -.3,
      tileTitle = 16.5,
      tileTitleTracking = -.2;
  static const violetSize = 19.5, violetTracking = -.9;
  static const badge = 13.0, cardIcon = 24.0, chipIcon = 13.0, handle = 16.0;
  static const pitcastIcon = 26.0, pitcastArrow = 8.0, pitcastTitleSize = 32.0;
  static const pitcastSubtitleSize = 12.2, pitcastNamesSize = 10.2;
  static const statsIconSize = 50.0,
      statsEyebrowSize = 16.0,
      statsWordSize = 32.5,
      captionSize = 12.0;
  static const tileIcon = 26.0, heroGlyph = 61.0, heroSeal = 13.0;
  static const guideTitleSize = 28.2, guideHelperSize = 12.0, guideClose = 7.5;
  static const bannerTitle = 32.0,
      bannerSubtitle = 16.0,
      doneSize = 15.0,
      dockIconSize = 22.0,
      body = 17.0;
  static const pitcastNamesAlpha = .9;

  // Copy.
  static const cardLabels = [
    'every lap counts',
    'Race day Reflex test',
    'custom home cards',
  ];
  static const cardNames = [
    'Every lap counts',
    'Race day reflex test',
    'Custom home cards',
  ];
  static const pitcastLabel = 'Read the weekend brief, Alex Vale and Sam Ives';
  static const statsLabel =
      'Race Stats. Switch between latest and season records';
  static const heroLabel = 'Exclusive widgets. Open Widget Studio';
  static const bannerLabel = 'Your race-day space. Open Widget Studio';
  static const guideTitleText = 'how to move cards?';
  static const guideHelperText = [
    'Hold a quick card and drag it to a new slot,',
    'then tap Done to keep the new order.',
  ];
}

/// Montserrat faces bundled with the block.
abstract final class PwbFont {
  static const medium = 'PaddockWidgetBentoMontserratMedium';
  static const semibold = 'PaddockWidgetBentoMontserratSemiBold';
  static const bold = 'PaddockWidgetBentoMontserratBold';
  static const extraBold = 'PaddockWidgetBentoMontserratExtraBold';
  static const black = 'PaddockWidgetBentoMontserratBlack';
}

/// A Montserrat style (CoreText draws without kerning changes; tracking in points).
TextStyle pwbStyle(
  String family,
  double size,
  Color color, {
  double tracking = 0,
}) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: color,
  letterSpacing: tracking,
);
