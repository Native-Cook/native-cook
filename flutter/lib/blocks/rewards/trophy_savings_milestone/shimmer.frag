#include <flutter/runtime_effect.glsl>

// trophyPaperApplauseShimmer: a narrow gold band with a broad shoulder sweeping across the cup, in the
// hero's 393 x 350 points. Returns premultiplied colour; the caller clips to the gold shapes.
uniform float uSweep;
uniform float uStrength;

out vec4 fragColor;

void main() {
  vec2 xy = FlutterFragCoord().xy;
  float curvedFace = (xy.x - 195.5) * (xy.x - 195.5) * 0.0007;
  float distanceToBand = xy.x + 0.28 * (xy.y - 160.0) + curvedFace - uSweep;
  float narrow = distanceToBand / 3.4;
  float broad = distanceToBand / 9.0;
  float core = exp(-0.5 * narrow * narrow);
  float shoulder = exp(-0.5 * broad * broad);
  float stemFalloff = 1.0 - 0.18 * smoothstep(218.0, 266.0, xy.y);
  float alpha = uStrength * stemFalloff * (0.50 * core + 0.14 * shoulder);
  vec3 gold = mix(vec3(1.0, 0.84, 0.30), vec3(1.0, 0.98, 0.82), core);
  fragColor = vec4(gold * alpha, alpha);
}
