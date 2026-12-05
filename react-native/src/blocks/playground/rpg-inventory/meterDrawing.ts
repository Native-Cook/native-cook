import {
  Skia,
  BlendMode,
  PaintStyle,
  StrokeCap,
  TileMode,
} from "@shopify/react-native-skia";
import type { RpgMeterState } from "./meter";
function color(rgb: number[], alpha: number, white = 0) {
  "worklet";
  return new Float32Array([
    rgb[0] + (1 - rgb[0]) * white,
    rgb[1] + (1 - rgb[1]) * white,
    rgb[2] + (1 - rgb[2]) * white,
    alpha,
  ]);
}
export function drawMeterParticles(
  s: RpgMeterState,
  width: number,
  height: number,
  tint: number[],
) {
  "worklet";
  const recorder = Skia.PictureRecorder(),
    c = recorder.beginRecording({ x: 0, y: 0, width, height });
  for (const p of s.sparks) {
    const t = p.age / p.life,
      a = Math.sin(t * Math.PI) * (1 - t * 0.4),
      speed = Math.sqrt(p.vx * p.vx + p.vy * p.vy),
      trail = Math.max(p.size, Math.min(14, speed * 0.06));
    const ux = speed > 0.01 ? p.vx / speed : 1,
      uy = speed > 0.01 ? p.vy / speed : 0,
      head = { x: p.x, y: p.y },
      tail = { x: p.x - ux * trail, y: p.y - uy * trail };
    const streak = Skia.Paint();
    streak.setAntiAlias(true);
    streak.setBlendMode(BlendMode.Plus);
    streak.setStyle(PaintStyle.Stroke);
    streak.setStrokeCap(StrokeCap.Round);
    streak.setStrokeWidth(p.size * 0.9);
    streak.setShader(
      Skia.Shader.MakeLinearGradient(
        tail,
        head,
        [color(tint, 0), color(tint, 0.95 * a, 0.85)],
        [0, 1],
        TileMode.Clamp,
      ),
    );
    const path = Skia.PathBuilder.Make();
    path.moveTo(tail.x, tail.y);
    path.lineTo(head.x, head.y);
    c.drawPath(path.detach(), streak);
    const glow = Skia.Paint();
    glow.setAntiAlias(true);
    glow.setBlendMode(BlendMode.Plus);
    glow.setShader(
      Skia.Shader.MakeRadialGradient(
        head,
        p.size * 2.2,
        [color(tint, 0.55 * a), color(tint, 0)],
        [0, 1],
        TileMode.Clamp,
      ),
    );
    c.drawCircle(head.x, head.y, p.size * 2.2, glow);
  }
  return recorder.finishRecordingAsPicture();
}
export function meterEdgeFade(width: number, height: number) {
  "worklet";
  const recorder = Skia.PictureRecorder(),
    c = recorder.beginRecording({ x: 0, y: 0, width, height }),
    margin = 20,
    p = Skia.Paint();
  p.setBlendMode(BlendMode.DstOut);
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
    p.setShader(
      Skia.Shader.MakeLinearGradient(
        { x: x0, y: y0 },
        { x: x1, y: y1 },
        colors,
        [0, 1],
        TileMode.Clamp,
      ),
    );
    c.drawRect({ x, y, width: w, height: h }, p);
  };
  if (width > margin * 2 && height > margin * 2) {
    edge(0, 0, 0, margin, 0, 0, width, margin);
    edge(0, height, 0, height - margin, 0, height - margin, width, margin);
    edge(0, 0, margin, 0, 0, 0, margin, height);
    edge(width, 0, width - margin, 0, width - margin, 0, margin, height);
  }
  return recorder.finishRecordingAsPicture();
}
