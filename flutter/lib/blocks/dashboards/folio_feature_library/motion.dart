import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

// The block's curves, tweens, springs and content (FolioFeatureLibraryMotion.swift and
// FolioFeatureLibraryData.swift).

/// The easings the block uses.
enum FflCurve {
  /// `Easing.linear`.
  linear,

  /// `OUT = Easing.bezier(0.23, 1, 0.32, 1)`, also PressScale's curve.
  out,

  /// Reanimated's default `withTiming` / `FadeIn` easing, `Easing.inOut(Easing.quad)`.
  inOutQuad,

  /// UIKit's default animation curve, used for the system's own scroll animation.
  systemEaseInOut,

  /// The system's modal slide (estimated in the Swift port).
  modal;

  static const _out = Cubic(.23, 1, .32, 1);
  static const _system = Cubic(.42, 0, .58, 1);
  static const _modal = Cubic(.2, .85, .25, 1);

  double value(double x) {
    final p = clamp01(x);
    if (p <= 0) return 0;
    if (p >= 1) return 1;
    switch (this) {
      case FflCurve.linear:
        return p;
      case FflCurve.out:
        return _out.transform(p);
      case FflCurve.inOutQuad:
        return p < .5 ? 2 * p * p : 1 - 2 * (1 - p) * (1 - p);
      case FflCurve.systemEaseInOut:
        return _system.transform(p);
      case FflCurve.modal:
        return _modal.transform(p);
    }
  }
}

/// A Reanimated shared value driven by `withTiming`: a new target in mid-flight retargets from
/// wherever the value is.
class FflTween {
  FflTween([double value = 0]) : from = value, to = value;

  double from, to, start = 0, duration = 0;
  FflCurve curve = FflCurve.linear;

  double value(double time) {
    if (duration <= 0) return to;
    return from + (to - from) * curve.value((time - start) / duration);
  }

  bool done(double time) => duration <= 0 || time >= start + duration;

  /// `shared.set(withTiming(target, { duration, easing }))`.
  void animate(double target, double seconds, FflCurve easing, double now) {
    from = value(now);
    to = target;
    start = now;
    duration = seconds;
    curve = easing;
  }

  /// `shared.set(value)`.
  void set(double value) {
    from = to = value;
    start = duration = 0;
    curve = FflCurve.linear;
  }

  /// `cancelAnimation(shared)`.
  void freeze(double now) => set(value(now));
}

/// `withSpring({ damping, stiffness, mass: 1 })` from 0 to 1 with no initial velocity, closed form.
class FflSpring {
  const FflSpring(this.damping, this.stiffness);
  final double damping, stiffness;

  double value(double time) {
    if (time <= 0) return 0;
    final omega = math.sqrt(stiffness);
    final zeta = damping / (2 * math.sqrt(stiffness));
    if (zeta < 1) {
      final damped = omega * math.sqrt(1 - zeta * zeta);
      final envelope = math.exp(-zeta * omega * time);
      return 1 -
          envelope *
              (math.cos(damped * time) +
                  (zeta * omega / damped) * math.sin(damped * time));
    }
    return 1 - math.exp(-omega * time) * (1 + omega * time);
  }
}

double lerp(double a, double b, double t) => a + (b - a) * t;

// MARK: - Content

enum FflScreen { explore, loading, library, detail }

enum FflBook { rituals, noticing }

/// Which control a library opened from, so closing returns to it.
enum FflOrigin { feature, recent, plus }

class FflFeature {
  const FflFeature(this.title, this.name, this.body, this.art, this.ink);
  final String title, name, body, art;
  final int ink;
}

class FflApp {
  const FflApp(this.icon, this.name, this.handle, this.body);
  final int icon;
  final String name, handle, body;
}

class FflBookData {
  const FflBookData(
    this.title,
    this.author,
    this.blurb,
    this.summary,
    this.lessons,
  );
  final String title, author, blurb, summary;
  final List<String> lessons;
}

abstract final class FflData {
  static const features = [
    FflFeature(
      'Non-fiction\nsummaries',
      'Non-fiction summaries',
      'This app gives you detailed outlines of popular non-fiction books to help you learn various topics easily.',
      'orb-book-green',
      0x0B4A2E,
    ),
    FflFeature(
      'Places to\nremember',
      'Places to remember',
      'Keep track of places you have been and dream of visiting with beautiful cards.',
      'glass-globe',
      0x0D3A73,
    ),
    FflFeature(
      'Portrait\nstudio',
      'Portrait studio',
      'Turn your photos into hand-drawn illustrated portraits in a few seconds.',
      'glass-portrait',
      0x0B5A5A,
    ),
    FflFeature(
      'Pantry\nrecipes',
      'Pantry recipes',
      'Snap your fridge and get recipes you can make tonight.',
      'orb-recipe',
      0x7A3B12,
    ),
  ];

  static const categories = [
    'Lifestyle',
    'Health & Fitness',
    'Mindfulness',
    'Cooking',
    'Learning',
  ];

  static const apps = [
    FflApp(
      0,
      'Weight room tracker',
      '@kaito',
      'Track your workouts, log sets, and make every session count.',
    ),
    FflApp(
      1,
      'Clear air today',
      '@priya',
      'Get real-time air quality updates for the streets you walk.',
    ),
    FflApp(
      2,
      'Stretch break coach',
      '@dani',
      'Get daily stretch routines tailored to your day.',
    ),
    FflApp(
      3,
      'Interval timer',
      '@unai',
      'Accurate intervals for runs, rows and rests.',
    ),
    FflApp(
      4,
      'Rep counter',
      '@noor',
      'Log your lifts, sets, and weights effortlessly.',
    ),
  ];

  static const recent = [
    FflApp(
      5,
      'Daily spend tracker',
      '@moonlit',
      'Quickly log and manage your daily expenses with ease.',
    ),
    FflApp(
      6,
      'Fridge planner',
      '@awa',
      'Plan meals around what is already waiting in your fridge.',
    ),
    FflApp(
      7,
      'Liner notes',
      '@kasra',
      'Keep a note on every album you fall in love with.',
    ),
    FflApp(
      3,
      'Night sky log',
      '@ines',
      'Note the stars you found and the clouds that hid them.',
    ),
    FflApp(
      0,
      'Plant days',
      '@theo',
      'Gentle reminders for every pot on the windowsill.',
    ),
  ];

  static const topics = [
    'Family',
    'Productivity',
    'Mindfulness',
    'Career',
    'Leadership',
    'Communication',
    'Psychology',
    'Parenting',
    'Marketing',
    'Design',
    'Art',
  ];

  static const moreTopics = [
    'Personal development',
    'Entrepreneurship',
    'Financial literacy',
    'Emotional intelligence',
    'Innovation',
  ];

  static const rituals = FflBookData(
    'Small Rituals',
    'Mira Wells',
    'A practical guide to building good habits, breaking bad ones, and mastering the small, consistent actions that lead to remarkable results.',
    '“Small Rituals” is a gentle, practical guide to changing a day by changing its smallest moments. Mira Wells shows how a walk without your phone, a page before breakfast or one promise you can keep quietly adds up, why the repeatable step matters more than the impressive one, and how to shape your rooms, your evenings and your calendar so the good choice becomes the easy one. It draws on habit research, design and plain everyday experience to make lasting change feel lighter, kinder and entirely within reach.',
    [
      'Start with a moment you already have: tie each new ritual to something you do every day, so it never needs a reminder.',
      'Make the next step small enough to repeat, even on a tired evening; consistency carries further than intensity.',
      'Shape the room, not just the will: put the book on the pillow and the phone in another room.',
      'Notice what feels better, not just what gets done, and let that feeling choose what you keep.',
    ],
  );

  static const noticing = FflBookData(
    'A Brief Tour of Almost Everything',
    'Theo Marsh',
    'A curious walk through science, from the first stars to the dinosaurs and the people who worked it all out.',
    'A familiar street still has something to show you. Look for a new color, listen for a quiet sound, or ask a better question. This short read explores how paying attention can turn an ordinary day into a small discovery.',
    [
      'Look at a familiar place with fresh eyes.',
      'Leave a little space for the unexpected.',
      'Keep one small observation from each day.',
    ],
  );

  static FflBookData book(FflBook id) =>
      id == FflBook.rituals ? rituals : noticing;

  static const placesNotice =
      'Keep a little list of places that spark your curiosity. Start with the coast, a forest path, or a city you have never seen.';
  static const portraitNotice =
      'A small portrait can become a different way to remember a moment. This original illustration is a preview from the collection.';
  static const inviteNotice =
      'Your invitation is ready. Explore any collection to make it yours.';
  static const shareNotice =
      'A personal shelf of original sample stories. Generated books stay in this session when you go back.';
}
