import {
  BlendMode,
  PaintStyle,
  StrokeCap,
  TileMode,
  Skia,
  type SkCanvas,
  type SkColor,
} from "@shopify/react-native-skia";
import type { RpgMagicState } from "./magicParticles";
function color(rgb: number[], alpha: number, white = 0): SkColor {
  "worklet";
  return new Float32Array([
    rgb[0] + (1 - rgb[0]) * white,
    rgb[1] + (1 - rgb[1]) * white,
    rgb[2] + (1 - rgb[2]) * white,
    alpha,
  ]);
}
function paint() {
  "worklet";
  const p = Skia.Paint();
  p.setAntiAlias(true);
  p.setBlendMode(BlendMode.Plus);
  return p;
}
function radial(
  canvas: SkCanvas,
  x: number,
  y: number,
  radius: number,
  colors: SkColor[],
  stops: number[],
) {
  "worklet";
  if (radius <= 0) return;
  const p = paint();
  p.setShader(
    Skia.Shader.MakeRadialGradient(
      { x, y },
      radius,
      colors,
      stops,
      TileMode.Clamp,
    ),
  );
  canvas.drawCircle(x, y, radius, p);
}
function spike(x: number, y: number, len: number, thick: number) {
  "worklet";
  const p = Skia.PathBuilder.Make();
  p.moveTo(x, y - len);
  p.quadTo(x, y, x + thick, y);
  p.quadTo(x, y, x, y + len);
  p.quadTo(x, y, x - thick, y);
  p.quadTo(x, y, x, y - len);
  p.close();
  return p.detach();
}
/** Same drawing order, gradients, paths and source-over/additive blends as StageFX. */
export function drawMagic(
  state: RpgMagicState,
  width: number,
  height: number,
  originX: number,
  originY: number,
  reach: number,
  rays: number,
  calm: boolean,
  fade: boolean,
) {
  "worklet";
  const recorder = Skia.PictureRecorder(),
    canvas = recorder.beginRecording({ x: 0, y: 0, width, height });
  canvas.saveLayer();
  const ox = width * originX,
    oy = height * originY,
    I = state.intensity,
    time = calm ? 0 : state.time,
    c = state.color;
  if (I > 0.01) {
    radial(
      canvas,
      ox,
      oy,
      reach,
      [color(c, 0.7 * I, 0.6), color(c, 0.28 * I), color(c, 0)],
      [0, 0.35, 1],
    );
    if (rays > 0.01) {
      const ray = paint();
      ray.setShader(
        Skia.Shader.MakeRadialGradient(
          { x: ox, y: oy },
          reach * 1.5,
          [color(c, 0.5 * I, 0.7), color(c, 0)],
          [0, 1],
          TileMode.Clamp,
        ),
      );
      ray.setImageFilter(Skia.ImageFilter.MakeBlur(4, 4, TileMode.Decal));
      for (let i = 0; i < 12; i++) {
        const a = i * 0.5236 + time * 0.06 * (i % 2 ? 1 : -1),
          spread = 0.035 + 0.025 * Math.sin(time * 0.9 + i * 1.7),
          len = reach * (1 + 0.4 * Math.sin(time * 0.6 + i * 2.3));
        const wedge = Skia.PathBuilder.Make();
        wedge.moveTo(ox, oy);
        wedge.lineTo(
          ox + Math.cos(a - spread) * len,
          oy + Math.sin(a - spread) * len,
        );
        wedge.lineTo(
          ox + Math.cos(a + spread) * len,
          oy + Math.sin(a + spread) * len,
        );
        wedge.close();
        ray.setAlphaf((0.45 + 0.35 * Math.sin(time * 1.3 + i * 0.9)) * rays);
        canvas.drawPath(wedge.detach(), ray);
      }
    }
  }
  for (const r of state.rings) {
    if (r.age < 0) continue;
    const t = r.age / r.life,
      e = 1 - Math.pow(1 - t, 3),
      radius = r.radius * e,
      fade = Math.pow(1 - t, 1.6);
    if (t < 0.35) {
      const f = 1 - t / 0.35;
      radial(
        canvas,
        r.x,
        r.y,
        r.radius * 0.55,
        [color(c, 0.85 * f, 0.7), color(c, 0.3 * f), color(c, 0)],
        [0, 0.4, 1],
      );
    }
    const glow = paint();
    glow.setStyle(PaintStyle.Stroke);
    glow.setStrokeWidth(10 * (1 - t) + 2);
    glow.setColor(color(c, 0.55 * fade));
    glow.setImageFilter(Skia.ImageFilter.MakeBlur(6, 6, TileMode.Decal));
    canvas.drawCircle(r.x, r.y, radius, glow);
    const core = paint();
    core.setStyle(PaintStyle.Stroke);
    core.setStrokeWidth(2.2 * (1 - t) + 0.6);
    core.setColor(color(c, 0.9 * fade, 0.65));
    canvas.drawCircle(r.x, r.y, radius, core);
  }
  for (const s of state.sparks) {
    const t = s.age / s.life;
    let a = Math.sin(t * Math.PI);
    if (s.kind === 2) {
      const twinkle = 0.55 + 0.45 * Math.sin(time * 2.4 + s.spin * 3);
      radial(
        canvas,
        s.x,
        s.y,
        s.size * 3,
        [color(c, 0.5 * a * twinkle, 0.5), color(c, 0)],
        [0, 1],
      );
      continue;
    }
    const p = paint();
    if (s.kind === 0) {
      p.setColor(color(c, 0.7 * a, 0.6));
      canvas.drawCircle(s.x, s.y, s.size, p);
      continue;
    }
    const twinkle =
      s.vx === 0 ? 0.72 + 0.28 * Math.sin(time * 17 + s.spin * 7) : 1;
    a *= twinkle;
    const r = s.size * (0.4 + 0.6 * a),
      speed = Math.sqrt(s.vx * s.vx + s.vy * s.vy);
    if (speed > 60) {
      const trail = Math.min(speed * 0.045, 18),
        head = { x: s.x, y: s.y },
        tail = {
          x: s.x - (s.vx / speed) * trail,
          y: s.y - (s.vy / speed) * trail,
        };
      const streak = paint();
      streak.setStyle(PaintStyle.Stroke);
      streak.setStrokeCap(StrokeCap.Round);
      streak.setStrokeWidth(r * 0.7);
      streak.setShader(
        Skia.Shader.MakeLinearGradient(
          tail,
          head,
          [color(c, 0), color(c, 0.8 * a, 0.6)],
          [0, 1],
          TileMode.Clamp,
        ),
      );
      const path = Skia.PathBuilder.Make();
      path.moveTo(tail.x, tail.y);
      path.lineTo(head.x, head.y);
      canvas.drawPath(path.detach(), streak);
    }
    radial(
      canvas,
      s.x,
      s.y,
      r * 2.6,
      [color(c, 0.45 * a), color(c, 0)],
      [0, 1],
    );
    canvas.save();
    canvas.rotate(s.spin * 30 + t * 50, s.x, s.y);
    p.setColor(color(c, a, 0.75));
    canvas.drawPath(spike(s.x, s.y, r * 2.1, r * 1.5), p);
    canvas.rotate(45, s.x, s.y);
    p.setColor(color(c, 0.55 * a, 0.5));
    canvas.drawPath(spike(s.x, s.y, r * 0.95, r * 0.8), p);
    radial(
      canvas,
      s.x,
      s.y,
      r * 0.6,
      [new Float32Array([1, 1, 1, a]), new Float32Array([1, 1, 1, 0])],
      [0, 1],
    );
    canvas.restore();
  }
  if (fade && width > 28 && height > 28) {
    const erase = Skia.Paint();
    erase.setBlendMode(BlendMode.DstOut);
    const colors = [
      new Float32Array([0, 0, 0, 1]),
      new Float32Array([0, 0, 0, 0]),
    ];
    const edge = (
      x0: number,
      y0: number,
      x1: number,
      y1: number,
      x: number,
      y: number,
      w: number,
      h: number,
    ) => {
      erase.setShader(
        Skia.Shader.MakeLinearGradient(
          { x: x0, y: y0 },
          { x: x1, y: y1 },
          colors,
          [0, 1],
          TileMode.Clamp,
        ),
      );
      canvas.drawRect({ x, y, width: w, height: h }, erase);
    };
    edge(0, 0, 0, 14, 0, 0, width, 14);
    edge(0, height, 0, height - 14, 0, height - 14, width, 14);
    edge(0, 0, 14, 0, 0, 0, 14, height);
    edge(width, 0, width - 14, 0, width - 14, 0, 14, height);
  }
  canvas.restore();
  return recorder.finishRecordingAsPicture();
}
