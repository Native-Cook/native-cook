import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'machine.dart';
import 'motion.dart';

// The shaders' floats in declaration order (`aura_page.frag`, `aura_shell.frag`), and the
// translation of the score into the shell's moving uniforms (Kotlin `auraMotionUniforms`).

void _rgb(Float32List f, int at, int hex) {
  f[at] = ((hex >> 16) & 255) / 255;
  f[at + 1] = ((hex >> 8) & 255) / 255;
  f[at + 2] = (hex & 255) / 255;
}

/// origin, cardWidth, pixelRatio and the six lamp tones: the 22 floats both shaders start with.
void _light(
  Float32List f,
  double ox,
  double oy,
  double cardWidth,
  double pixelRatio,
) {
  f[0] = ox;
  f[1] = oy;
  f[2] = cardWidth;
  f[3] = pixelRatio;
  _rgb(f, 4, AuraTone.page);
  _rgb(f, 7, AuraTone.lampLeftCore);
  _rgb(f, 10, AuraTone.lampLeftEdge);
  _rgb(f, 13, AuraTone.lampLowCore);
  _rgb(f, 16, AuraTone.lampLowEdge);
  _rgb(f, 19, AuraTone.lampHigh);
}

void setPageUniforms(
  ui.FragmentShader shader,
  double ox,
  double oy,
  double cardWidth,
  double pixelRatio,
) {
  final f = Float32List(22);
  _light(f, ox, oy, cardWidth, pixelRatio);
  for (var i = 0; i < f.length; i++) {
    shader.setFloat(i, f[i]);
  }
}

// Float indices of the shell's moving uniforms.
const _opaque = 24;
const _actionRects = 67;
const _pressValues = 83;
const _lipPoses = 119;
const _liquidState = 139;
const _dropPose = 143;
const _dropShape = 147;
const _neckPose = 151;
const _sendFx = 155;
const _landing = 159;
const _liquidOptics = 163;
const _neckJoin = 167;
const _liquidBounds = 168;
const _dropCast = 172;
const _castBounds = 175;
const _poolWave = 179;
const shellFloats = 181;

/// The shell's floats: constants written once per width, the moving part by [update].
class AuraShellUniforms {
  AuraShellUniforms(this.width, double pixelRatio) {
    final u = width / AuraDesign.design;
    final f = floats;
    _light(f, AuraDesign.bleed, AuraDesign.bleed, width, pixelRatio);
    f[22] = AuraDesign.radius * u;
    f[23] = AuraDesign.bleed;
    f[24] = 0; // opaque: no Reduce Transparency setting reaches Flutter
    f[25] = AuraTone.shellClear;
    _rgb(f, 26, AuraTone.shell);
    _rgb(f, 29, AuraTone.ink);
    _four(32, 12 * u, 12 * u, 338 * u, 156 * u);
    f[36] = 32 * u;
    f[37] = 40 * u;
    f[38] = 164 * u;
    f[39] = 21 * u;
    f[40] = auraSlotX(0) * u;
    f[41] = AuraDesign.pitch * u;
    _rgb(f, 42, AuraTone.heroCore);
    _rgb(f, 45, AuraTone.heroMid);
    _rgb(f, 48, AuraTone.heroLeft);
    _rgb(f, 51, AuraTone.heroEdge);
    _four(54, 12 * u, 201 * u, 338 * u, 80 * u);
    f[58] = 24 * u;
    _four(59, 1, 1, 1, .045);
    _four(63, 1, 1, 1, .16);
    _rgb(f, 87, AuraTone.pillowTop);
    _rgb(f, 90, AuraTone.pillowMid);
    _rgb(f, 93, AuraTone.pillowLow);
    _rgb(f, 96, AuraTone.pillowShine);
    _rgb(f, 99, AuraTone.accentTop);
    _rgb(f, 102, AuraTone.accentMid);
    _rgb(f, 105, AuraTone.accentLow);
    _rgb(f, 108, AuraTone.accentShine);
    _four(111, 3 * u, 7 * u, 3 * u, 3.5 * u);
    _four(115, 1.5 * u, 2 * u, .65 * u, u);
  }

  final double width;
  final floats = Float32List(shellFloats);
  final _pose = AuraPose();
  final _send = AuraSendPose();
  final _moments = AuraMoments();
  final _frames = AuraActionFrames();

  void _four(int at, double x, double y, double z, double w) {
    floats[at] = x;
    floats[at + 1] = y;
    floats[at + 2] = z;
    floats[at + 3] = w;
  }

  /// Writes every float into [shader] (it keeps them between frames).
  void apply(ui.FragmentShader shader, {bool all = false}) {
    for (var i = all ? 0 : _opaque; i < shellFloats; i++) {
      shader.setFloat(_slot[i], floats[i]);
    }
  }

  // aura_shell.frag holds its uniforms in one `vec4 U[59]` (Metal binds at most 31
  // separate ones), one vec4 per uniform or array element: the float at logical index i
  // goes to float _slot[i] of that array.
  static const _sizes = [
    2, 1, 1, 3, 3, 3, 3, 3, 3, 1, 1, 1, 1, 3, 3, 4, 2, 2, 2, 3, 3, 3, 3, 4, 1, 4, 4, //
    4, 4, 4, 4, 4, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, //
    1, 4, 3, 4, 2,
  ];
  static final Int32List _slot = () {
    final out = Int32List(shellFloats);
    var i = 0;
    for (var s = 0; s < _sizes.length; s++) {
      for (var c = 0; c < _sizes[s]; c++) {
        out[i++] = s * 4 + c;
      }
    }
    return out;
  }();

  void update(AuraDrive d) {
    final u = width / AuraDesign.design;
    final f = floats;
    final chosen = d.chosen,
        formed = d.formed.value,
        leaving = d.leaving,
        unformed = d.unformed.value;
    final pullX = d.pullX.value, pullY = d.pullY.value, clock = d.clock.value;
    final nudge = d.nudge.value, entered = d.entered.value;
    final sending = d.phase == AuraPhase.sending && chosen >= 0;
    final pulled = chosen >= 0 && (pullX != 0 || pullY != 0);
    final moving = sending || pulled;
    final weightedHalo = chosen >= 0
        ? auraDropHalo(d.weight.value)
        : AuraFlow.halo;
    final s = _send.of(clock, d.fromY);
    for (var index = 0; index < 5; index++) {
      auraLipPose(_pose, index, chosen, formed, leaving, unformed);
      final absent = index == chosen && moving;
      final growing = sending && index == chosen ? s.bud : 0.0;
      final arrival = entered >= 0
          ? auraEnterScale(index, entered)
          : _pose.scale;
      final faceScale = absent ? growing : arrival;
      final at = _lipPoses + index * 4;
      f[at] = (auraSlotX(index) + (absent ? 0 : _pose.dx)) * u;
      f[at + 1] =
          (AuraDesign.lipCy +
              (absent ? 0 : _pose.dy) +
              auraNudgeDip(index, nudge)) *
          u;
      final radius = faceScale > 0
          ? AuraDesign.avatar / 2 * faceScale + AuraDesign.ring
          : 0.0;
      final ringHalo = absent
          ? 0.0
          : (index == chosen
                ? _pose.halo / AuraFlow.halo * weightedHalo
                : _pose.halo);
      f[at + 2] = radius * u;
      f[at + 3] = ringHalo * u;
    }
    auraLipPose(_pose, chosen, chosen, formed, leaving, unformed);
    final halo = _pose.halo;
    final slot = auraSlotX(chosen);
    final dropX = sending ? d.fromX : slot + _pose.dx + pullX;
    final dropY = sending
        ? s.y
        : AuraDesign.lipCy + _pose.dy + pullY + auraNudgeDip(chosen, nudge);
    const rootY = AuraDesign.heroY + AuraDesign.heroH;
    final rootX = slot + (dropX - slot) * .2;
    final radius =
        AuraDesign.avatar / 2 +
        AuraDesign.ring +
        halo / AuraFlow.halo * weightedHalo;
    final bodyWide = sending ? s.wide : 1.0;
    final bodyTall = sending ? s.tall : 1.0;
    final contact = sending
        ? auraClamp(
            (clock - _moments.of(d.fromY).impact + AuraFlow.squash) /
                AuraFlow.squash,
          )
        : 0.0;
    final castDown = 3 * (1 - contact * .45);
    final castReach = 5 * (1 - contact * .45);
    final depth = sending ? d.fromY - AuraDesign.lipCy - AuraFlow.sag : pullY;
    final joined = auraClamp(depth / AuraFlow.blend);
    final rootWidth = auraNeckRoot(depth);
    f[_neckJoin] = joined * joined * (3 - 2 * joined);
    for (var i = 0; i < 4; i++) {
      f[_pressValues + i] = d.press[i].value;
    }
    final fr = _frames.of(d.wide.value);
    for (var i = 0; i < 4; i++) {
      _four(
        _actionRects + i * 4,
        fr.xs[i] * u,
        AuraDesign.actionsY * u,
        fr.widths[i] * u,
        AuraDesign.actionsH * u,
      );
    }
    _four(
      _landing,
      d.fromX * u,
      auraLandY * u,
      sending ? s.rim : 1.0,
      fr.kiss * u,
    );
    _four(
      _liquidState,
      chosen >= 0 || leaving >= 0 || nudge >= 0 || entered >= 0 ? 1 : 0,
      chosen >= 0 ? chosen.toDouble() : -1,
      sending ? 1 : 0,
      u,
    );
    _four(
      _dropPose,
      dropX * u,
      dropY * u,
      radius * u,
      (AuraDesign.avatar / 2 + AuraDesign.ring) * u,
    );
    _four(
      _dropShape,
      bodyWide,
      bodyTall,
      sending ? s.presence : 1.0,
      sending ? s.neck : 1.0,
    );
    _four(
      _neckPose,
      rootX * u,
      rootY * u,
      auraNeckWaist(depth) * u,
      AuraFlow.blend * u,
    );
    _four(
      _sendFx,
      sending ? s.lipKick * u : 0.0,
      sending ? s.cushion : 1.0,
      sending ? s.rippleRadius * u : 0.0,
      sending ? s.rippleStrength : 0.0,
    );
    _four(
      _liquidOptics,
      rootWidth * u,
      AuraFlow.halo * u,
      moving ? 1 : 0,
      math.min(halo / AuraFlow.halo, 1.0),
    );
    _four(
      _liquidBounds,
      (math.min(rootX - rootWidth, dropX - radius * bodyWide) -
              AuraFlow.blend * 2) *
          u,
      (math.min(rootY, dropY - radius * bodyTall) - AuraFlow.blend * 2) * u,
      (math.max(rootX + rootWidth, dropX + radius * bodyWide) +
              AuraFlow.blend * 2) *
          u,
      (dropY + radius * bodyTall + AuraFlow.blend * 2) * u,
    );
    f[_dropCast] = castDown * u;
    f[_dropCast + 1] = castReach * u;
    f[_dropCast + 2] =
        .24 *
        math.min(halo / AuraFlow.halo, 1.0) *
        (sending ? 1 - s.taken : 1.0);
    final reachX = (radius + castReach * 2) * bodyWide,
        reachY = (radius + castReach * 2) * bodyTall;
    _four(
      _castBounds,
      (dropX - reachX) * u,
      (dropY + castDown - reachY) * u,
      (dropX + reachX) * u,
      (dropY + castDown + reachY) * u,
    );
    f[_poolWave] = sending ? s.waveRadius * u : 0;
    f[_poolWave + 1] = sending ? s.waveStrength : 0;
  }
}
