import {
  Skia,
  BlendMode,
  PaintStyle,
  TileMode,
} from "@shopify/react-native-skia";
import type { RpgLiquidState } from "./liquid";
import type { Bottle } from "./potions";
import { bottleMeta } from "./bottleMeta";
function color(rgb: number[], alpha: number, white = 0) {
  "worklet";
  return new Float32Array([
    rgb[0] + (1 - rgb[0]) * white,
    rgb[1] + (1 - rgb[1]) * white,
    rgb[2] + (1 - rgb[2]) * white,
    alpha,
  ]);
}
export function liquidSurfacePoints(
  s: RpgLiquidState,
  kind: Bottle,
  animating: boolean,
) {
  "worklet";
  const b = bottleMeta[kind],
    left = b.left * 640,
    right = b.right * 640,
    span = right - left,
    center = (left + right) / 2;
  const x0 = Math.max(left - span * 0.25, 1),
    width = Math.min(right + span * 0.25, 639) - x0;
  const base = (b.empty + (b.full - b.empty) * s.level) * 768;
  return Array.from({ length: 36 }, (_, i) => {
    const x = x0 + (width * i) / 35;
    const idle = animating
      ? Math.sin(s.time * 1.9 + i * 0.45) * 2.2 +
        Math.sin(s.time * 1.1 - i * 0.3) * 1.6
      : 0;
    return {
      x,
      y: Math.max(
        8,
        Math.min(
          760,
          base + (x - center) * Math.tan(s.tilt) + s.heights[i] + idle,
        ),
      ),
    };
  });
}
export function liquidSurfacePaths(
  s: RpgLiquidState,
  kind: Bottle,
  animating: boolean,
) {
  "worklet";
  const points = liquidSurfacePoints(s, kind, animating),
    b = bottleMeta[kind],
    depth = (b.right - b.left) * 640 * 0.09;
  const body = Skia.PathBuilder.Make(),
    lens = Skia.PathBuilder.Make();
  body.moveTo(points[0].x, points[0].y);
  lens.moveTo(points[0].x, points[0].y);
  for (let i = 1; i < 36; i++) {
    body.lineTo(points[i].x, points[i].y);
    lens.lineTo(points[i].x, points[i].y);
  }
  body.lineTo(points[35].x, 768);
  body.lineTo(points[0].x, 768);
  body.close();
  for (let i = 35; i >= 0; i--) {
    const u = (i / 35) * 2 - 1,
      lift = depth * Math.sqrt(Math.max(0, 1 - u * u * 0.45));
    lens.lineTo(points[i].x, points[i].y - lift);
  }
  lens.close();
  return { body: body.detach(), lens: lens.detach() };
}
export function drawLiquidParticles(
  s: RpgLiquidState,
  kind: Bottle,
  top: number[],
  animating: boolean,
) {
  "worklet";
  const recorder = Skia.PictureRecorder(),
    c = recorder.beginRecording({ x: 0, y: 0, width: 640, height: 768 }),
    b = bottleMeta[kind];
  const span = (b.right - b.left) * 640,
    cx = (b.left + b.right) * 320,
    floor = b.empty * 768,
    base = (b.empty + (b.full - b.empty) * s.level) * 768,
    depth = Math.max(floor - base, 40);
  for (const bubble of s.bubbles) {
    const rise = Math.max(0, Math.min(1, bubble.y / depth)),
      r = bubble.radius * Math.min(1, bubble.age / 0.2) * (0.8 + 0.35 * rise);
    if (r < 0.5) continue;
    const x =
        cx +
        bubble.x * span * 0.3 +
        Math.sin(s.time * 2.6 + bubble.phase) * (2 + 7 * rise),
      y = floor - bubble.y;
    const bead = Skia.Paint();
    bead.setAntiAlias(true);
    bead.setBlendMode(BlendMode.Plus);
    bead.setShader(
      Skia.Shader.MakeRadialGradient(
        { x, y },
        r,
        [
          color(top, 0.04, 0.6),
          color(top, 0.1, 0.6),
          new Float32Array([1, 1, 1, 0.42]),
          new Float32Array([1, 1, 1, 0]),
        ],
        [0, 0.6, 0.86, 1],
        TileMode.Clamp,
      ),
    );
    c.drawCircle(x, y, r, bead);
    const under = Skia.Paint();
    under.setAntiAlias(true);
    under.setBlendMode(BlendMode.Plus);
    under.setShader(
      Skia.Shader.MakeRadialGradient(
        { x, y: y + r * 0.42 },
        r * 0.55,
        [color(top, 0.3, 0.7), color(top, 0, 0.7)],
        [0, 1],
        TileMode.Clamp,
      ),
    );
    c.drawCircle(x, y + r * 0.42, r * 0.55, under);
    const pin = { x: x - r * 0.36, y: y - r * 0.38 },
      shine = Skia.Paint();
    shine.setAntiAlias(true);
    shine.setBlendMode(BlendMode.Plus);
    shine.setShader(
      Skia.Shader.MakeRadialGradient(
        pin,
        r * 0.34,
        [new Float32Array([1, 1, 1, 0.95]), new Float32Array([1, 1, 1, 0])],
        [0, 1],
        TileMode.Clamp,
      ),
    );
    c.drawCircle(pin.x, pin.y, r * 0.34, shine);
  }
  for (const pop of s.pops) {
    const e = 1 - (1 - pop.t) * (1 - pop.t),
      ring = Skia.Paint();
    ring.setAntiAlias(true);
    ring.setBlendMode(BlendMode.Plus);
    ring.setStyle(PaintStyle.Stroke);
    ring.setStrokeWidth(1.8 * (1 - pop.t) + 0.5);
    ring.setColor(color(top, 0.42 * (1 - pop.t) * (1 - pop.t), 0.6));
    c.save();
    c.translate(pop.x, pop.y);
    c.scale(1, 0.4);
    c.drawCircle(0, 0, pop.r * (1 + 2.2 * e), ring);
    c.restore();
  }
  const front = liquidSurfacePoints(s, kind, animating),
    rim = Skia.PathBuilder.Make();
  rim.moveTo(front[0].x, front[0].y);
  for (let i = 1; i < 36; i++) rim.lineTo(front[i].x, front[i].y);
  const rimPaint = Skia.Paint();
  rimPaint.setAntiAlias(true);
  rimPaint.setStyle(PaintStyle.Stroke);
  rimPaint.setStrokeWidth(2.6);
  rimPaint.setColor(color(top, 0.8, 1 - (1 - 0.42) * (1 - 0.55)));
  c.drawPath(rim.detach(), rimPaint);
  return recorder.finishRecordingAsPicture();
}
export function drawLiquidGlints(s: RpgLiquidState, kind: Bottle) {
  "worklet";
  const recorder = Skia.PictureRecorder(),
    c = recorder.beginRecording({ x: 0, y: 0, width: 640, height: 768 }),
    b = bottleMeta[kind],
    span = (b.right - b.left) * 640;
  for (const g of s.glints) {
    const life = g.t / 0.9,
      a = Math.sin(life * Math.PI),
      size = 28 * a,
      x = b.left * 640 + g.x * span,
      y = (b.full + (b.empty - b.full) * g.y) * 768;
    const star = Skia.PathBuilder.Make();
    star.moveTo(x, y - size);
    star.quadTo(x, y, x + size * 0.3, y);
    star.quadTo(x, y, x, y + size);
    star.quadTo(x, y, x - size * 0.3, y);
    star.quadTo(x, y, x, y - size);
    star.close();
    const p = Skia.Paint();
    p.setAntiAlias(true);
    p.setBlendMode(BlendMode.Plus);
    p.setColor(new Float32Array([1, 1, 1, 0.9 * a]));
    c.save();
    c.rotate(life * 40, x, y);
    c.drawPath(star.detach(), p);
    c.restore();
  }
  return recorder.finishRecordingAsPicture();
}
