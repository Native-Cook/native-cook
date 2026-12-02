import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

abstract final class VoiceNoteComposerMetrics {
  static const width = 350.0;
  static const height = 300.0;
  static const radius = 32.0;
  static const pad = 16.0;
  static const incomingY = 24.0;
  static const incomingWidth = 166.0;
  static const incomingHeight = 40.0;

  /// Top of the composer row: the round plus, then the pill.
  static const rowY = height - pad - pillHeight;
  static const plus = 40.0;
  static const pillX = pad + plus + 8;
  static const pillWidth = width - pad - pillX;
  static const pillHeight = 44.0;

  /// Inside the pill: the button at its right end, the discard cross, the right edge of the timer.
  static const mainX = pillWidth - 4 - 36;
  static const discardX = mainX - 30;
  static const timerRight = mainX - 8;

  // The waveform: sixteen bars a second, 2 points wide and 2 apart.
  static const rate = 16.0;
  static const pitch = 4.0;
  static const barMin = 3.0;
  static const barMax = 22.0;

  /// Seconds a new bar takes to reach its height.
  static const growSeconds = .12;

  /// Where the live bars are born and where they have faded out, inside the pill.
  static const liveRight = timerRight - 44;
  static const liveLeft = 14.0;
  static const liveFade = 18.0;
  static const liveBars = 44;
  static const previewX = 44.0;
  static const previewBars = 28;
  static const ripple = .35;
  static const shortestTake = .4;

  // The sent bubble: 12 points of padding, the play button and the bars, then one line of text.
  static const bubbleWidth = 220.0;
  static const bubbleHeight = 82.0;
  static const bubbleGap = 14.0;
  static const bubbleBars = 38;
  static const bubbleTextY = 52.0;
  static const bubbleText = bubbleWidth - 24 - 40;
  static const textLine = 18.0;
  static const shimmerWidth = 48.0;
  static const shimmerSeconds = 1.1;

  /// Seconds between the send and the transcript.
  static const generateSeconds = 1.4;

  // autoPlay (seconds): each press lasts `pressSeconds`, and the take is 2.4 s long. The loop is a
  // whole number of seconds, so the drawn caret blinks in step with it.
  static const loop = 9.0;
  static const recordAt = .8;
  static const stopAt = 3.2;
  static const playAt = 3.9;
  static const sendAt = 4.9;
  static const fadeAt = 8.3;
  static const pressSeconds = .12;

  /// After a touch the script waits this long, then starts again from rest.
  static const resumeAfter = 4.0;

  /// The press of a button: 0.86 on SwiftUI's strong ease-out over 0.13 s.
  static const pressScale = .86;
  static const pressDuration = .13;

  static const Rect pill = Rect.fromLTWH(pillX, rowY, pillWidth, pillHeight);
}

abstract final class VoiceNoteComposerPalette {
  static final ink = rgb(0x243447);
  static final mute = rgb(0x243447, .55);
  static final faint = rgb(0x243447, .32);
  static final frost = rgb(0xFFFFFF, .55);

  /// The darker disc behind stop, send and the bubble's play button.
  static final well = rgb(0x243447, .1);
  static final sky = [
    rgb(0x8FA3C4),
    rgb(0xC5B5C6),
    rgb(0xF6C7A0),
    rgb(0xF7B25E),
  ];
  static const skyStops = [0.0, .36, .68, 1.0];

  /// The shimmer's windows: how wide each is, and how much ink its copy of the label adds.
  static const shimmerWindows = [(48.0, .3), (22.0, .45)];
}

/// The preview lands a little past its place as a bubble and settles.
const liftBack = Cubic(.34, 1.4, .64, 1);
const softBack = Cubic(.3, 1.3, .6, 1);

/// How loud sample [k] of the take is, 0…1: a fixed pattern with the rise and fall of speech.
double voiceLevel(int k) {
  final x = k.toDouble();
  final phrase = .55 + .45 * math.sin(x * .45 + 1);
  final grain = .3 + .7 * (math.sin(x * 2.3 + .7) * math.cos(x * .9)).abs();
  return math.min(1, math.max(.08, phrase * grain * 1.3));
}

/// One swing that dies away within a third of a second.
double voiceWobble(double t) =>
    t <= 0 ? 0 : math.sin(22 * t) * math.exp(-9 * t);

/// Seconds as "0:07".
String voiceClock(double seconds) {
  final whole = math.max(0, seconds.floor());
  return '${whole ~/ 60}:${whole % 60 < 10 ? '0' : ''}${whole % 60}';
}

/// A number easing towards a target from where it stands (Swift's `Tween`), read at any time.
class VoiceNoteTween {
  VoiceNoteTween(double value) : _from = value, _to = value;

  double _from, _to, _start = -1e9, _duration = 0;
  Curve _curve = Curves.linear;

  double get target => _to;

  double at(double now) {
    if (_duration <= 0) return _to;
    final t = clamp01((now - _start) / _duration);
    if (t >= 1) return _to;
    return _from + (_to - _from) * _curve.transform(t);
  }

  bool settled(double now) => _duration <= 0 || now - _start >= _duration;

  void jump(double value) {
    _from = _to = value;
    _duration = 0;
  }

  void retarget(double target, double now, double duration, Curve curve) {
    _from = at(now);
    _to = target;
    _start = now;
    _duration = duration;
    _curve = curve;
  }
}

enum VoiceNotePhase { idle, recording, preview }

enum VoiceNoteControl { attach, main, play, discard, bubble }

/// What a press of the main button did, so the widget can call the right callback.
enum VoiceNoteAction { none, recordStart, recordEnd, sendVoice, sendText }

typedef _K = VoiceNoteComposerMetrics;

/// Everything the composer shows. The script and a person press the same buttons, so a still is the
/// script's moments replayed from rest.
class VoiceNoteComposerModel {
  bool reduced = false;

  /// True while the autoPlay script owns the composer.
  bool playing = false;
  bool hasText = false;
  var phase = VoiceNotePhase.idle;
  bool previewPlaying = false, bubblePlaying = false, transcribed = false;

  /// True between the send and the transcript: the label shimmers.
  bool generating = false;

  /// True from a send until the next take: the preview rides up with the bubble as it fades.
  bool carrying = false;

  // 0…1 each: how much of the take, of the preview and of the typed text's send arrow shows.
  final rec = VoiceNoteTween(0),
      pre = VoiceNoteTween(0),
      arm = VoiceNoteTween(0);

  /// 0…1 with an overshoot: the preview on its way from the composer to its place as a bubble.
  final lift = VoiceNoteTween(0), unfold = VoiceNoteTween(0);

  /// 0…1: the bubble fading away.
  final gone = VoiceNoteTween(1);

  /// One press scale per button; the script holds [scriptPress], a finger holds [fingerPress].
  final presses = [for (final _ in VoiceNoteControl.values) VoiceNoteTween(0)];
  VoiceNoteControl? scriptPress, fingerPress;

  double epoch = 0, recordAt = -1e9, stopAt = -1e9, previewAt = -1e9;
  double bubbleAt = -1e9, sentAt = -1e9;

  /// Seconds of the take in the composer, and of the one in the bubble.
  double take = 1, sent = 1;

  /// The screen's own delayed work: the transcript arriving, the preview and the bubble ending.
  double? transcriptAt, previewEndAt, bubbleEndAt;

  /// Set when a take or a transcript arrives without the script: the widget restarts its pause.
  bool wantsResume = false;

  double press(VoiceNoteControl c, double now) => presses[c.index].at(now);

  bool settled(double now) =>
      transcriptAt == null &&
      previewEndAt == null &&
      bubbleEndAt == null &&
      rec.settled(now) &&
      pre.settled(now) &&
      arm.settled(now) &&
      lift.settled(now) &&
      unfold.settled(now) &&
      gone.settled(now) &&
      presses.every((p) => p.settled(now));

  void _updatePresses(double now) {
    for (final c in VoiceNoteControl.values) {
      final target = scriptPress == c || fingerPress == c ? 1.0 : 0.0;
      final p = presses[c.index];
      if (p.target != target) {
        p.retarget(target, now, _K.pressDuration, easeOutStrong);
      }
    }
  }

  void holdScript(VoiceNoteControl? c, double now) {
    scriptPress = c;
    _updatePresses(now);
  }

  void holdFinger(VoiceNoteControl? c, double now) {
    fingerPress = c;
    _updatePresses(now);
  }

  void setHasText(bool value, double now) {
    if (value == hasText) return;
    hasText = value;
    arm.retarget(value ? 1 : 0, now, .15, Curves.easeOut);
  }

  /// Runs the delayed work that is due by [now], each at its own time.
  void runTimers(double now) {
    while (true) {
      double? next;
      for (final t in [transcriptAt, previewEndAt, bubbleEndAt]) {
        if (t != null && t <= now && (next == null || t < next)) next = t;
      }
      if (next == null) return;
      if (next == transcriptAt) {
        transcriptAt = null;
        generating = false;
        transcribed = true;
        unfold.retarget(1, next, .45, softBack);
        // A transcript that nobody touches is cleared like any other pause.
        if (!playing) wantsResume = true;
      } else if (next == previewEndAt) {
        previewEndAt = null;
        previewPlaying = false;
      } else {
        bubbleEndAt = null;
        bubblePlaying = false;
      }
    }
  }

  VoiceNoteAction pressMain(double now) {
    switch (phase) {
      case VoiceNotePhase.recording:
        stopRecording(now);
        return VoiceNoteAction.recordEnd;
      case VoiceNotePhase.preview:
        sendVoice(now);
        return VoiceNoteAction.sendVoice;
      case VoiceNotePhase.idle:
        if (hasText) return VoiceNoteAction.sendText;
        startRecording(now);
        return VoiceNoteAction.recordStart;
    }
  }

  void startRecording(double now) {
    phase = VoiceNotePhase.recording;
    recordAt = now;
    rec.retarget(1, now, .2, Curves.easeOut);
  }

  void stopRecording(double now) {
    take = math.max(_K.shortestTake, now - recordAt);
    stopAt = now;
    phase = VoiceNotePhase.preview;
    carrying = false;
    rec.retarget(0, now, .18, Curves.easeOut);
    pre.retarget(1, now, .22, Curves.easeOut);
    if (!playing) wantsResume = true;
  }

  void togglePreview(double now) {
    previewPlaying = !previewPlaying;
    previewAt = now;
    previewEndAt = previewPlaying ? now + take : null;
  }

  void toggleBubble(double now) {
    bubblePlaying = !bubblePlaying;
    bubbleAt = now;
    bubbleEndAt = bubblePlaying ? now + sent : null;
  }

  void discard(double now) {
    phase = VoiceNotePhase.idle;
    previewPlaying = false;
    previewEndAt = null;
    pre.retarget(0, now, .2, Curves.easeOut);
  }

  /// The preview leaves the composer and becomes the bubble; the transcript follows by itself.
  void sendVoice(double now) {
    sent = take;
    sentAt = now;
    phase = VoiceNotePhase.idle;
    previewPlaying = false;
    bubblePlaying = false;
    previewEndAt = bubbleEndAt = null;
    transcribed = false;
    generating = true;
    carrying = true;
    pre.retarget(0, now, .3, Curves.easeOut);
    lift
      ..jump(0)
      ..retarget(
        1,
        now,
        reduced ? .2 : .5,
        reduced ? Curves.easeOut : liftBack,
      );
    unfold.jump(0);
    gone.jump(0);
    transcriptAt = now + _K.generateSeconds;
  }

  void fadeBubble(double now) {
    bubblePlaying = false;
    bubbleEndAt = null;
    generating = false;
    gone.retarget(1, now, .35, Curves.easeInOut);
  }

  /// Back to the empty composer, whatever it was doing.
  void reset(double now) {
    phase = VoiceNotePhase.idle;
    previewPlaying = false;
    previewEndAt = null;
    rec.retarget(0, now, .2, Curves.easeOut);
    pre.retarget(0, now, .2, Curves.easeOut);
  }

  static const _script = [
    (_K.recordAt, VoiceNoteControl.main),
    (_K.stopAt, VoiceNoteControl.main),
    (_K.playAt, VoiceNoteControl.play),
    (_K.sendAt, VoiceNoteControl.main),
  ];

  /// Plays the script's moments in (from, to] of a loop that began at [loopStart].
  void playBetween(double from, double to, double loopStart) {
    for (final (at, control) in _script) {
      if (at > from && at <= to) {
        runTimers(loopStart + at);
        holdScript(control, loopStart + at);
      }
      final up = at + _K.pressSeconds;
      if (up > from && up <= to) {
        final now = loopStart + up;
        runTimers(now);
        holdScript(null, now);
        if (control == VoiceNoteControl.play) {
          togglePreview(now);
        } else {
          pressMain(now);
        }
      }
    }
    if (_K.fadeAt > from && _K.fadeAt <= to) {
      runTimers(loopStart + _K.fadeAt);
      fadeBubble(loopStart + _K.fadeAt);
    }
    runTimers(loopStart + to);
  }

  /// The composer as the loop stands at [t], replayed from rest with the previous loop behind it.
  static VoiceNoteComposerModel at(double t, {bool reduced = false}) {
    final m = VoiceNoteComposerModel()
      ..playing = true
      ..reduced = reduced;
    m
      ..playBetween(-1, _K.loop, -_K.loop)
      ..playBetween(-1, t, 0);
    return m;
  }
}

/// Where the sent bubble stands at one instant: its box, corners and the opacity of fill and ink.
class VoiceNoteBubble {
  Rect rect = Rect.zero;
  double radius = 0, fill = 0, ink = 0;

  /// How far a sent preview has been carried away from the pill.
  Offset carry = Offset.zero;

  void update(VoiceNoteComposerModel m, double now) {
    final lift = m.lift.at(now),
        unfold = m.unfold.at(now),
        gone = m.gone.at(now);
    final height = _K.bubbleHeight + _K.textLine * unfold;
    const placeX = _K.width - _K.pad - _K.bubbleWidth;
    final placeY = _K.rowY - _K.bubbleGap - height;
    // It starts as the pill itself and lands a little past its place; a fading one drifts up.
    final still = m.reduced;
    final t = still ? 1.0 : lift;
    final rise = still ? 0.0 : -8 * gone;
    rect = Rect.fromLTWH(
      _K.pillX + (placeX - _K.pillX) * t,
      _K.rowY + (placeY - _K.rowY) * t + rise,
      _K.pillWidth + (_K.bubbleWidth - _K.pillWidth) * t,
      _K.pillHeight + (height - _K.pillHeight) * t,
    );
    radius = _K.pillHeight / 2 + (18 - _K.pillHeight / 2) * clamp01(t);
    fill = math.min(1.0, math.max(lift, 0) * 6) * (1 - gone);
    ink = clamp01((lift - .6) / .3) * (1 - gone);
    carry = m.carrying
        ? Offset(rect.left - _K.pillX, rect.top - _K.rowY)
        : Offset.zero;
  }
}
