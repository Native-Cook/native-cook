#include <flutter/runtime_effect.glsl>

// Logical stage coordinates and material controls, shared by the main shell and thumbnails.
uniform vec4 uFrame;   // center x, center y, radius, camera orbit radians
uniform vec4 uPose;    // shell yaw, pattern family, shell index, opacity
uniform vec4 uBase;
uniform vec4 uEnamel;
uniform vec4 uInlay;
out vec4 fragColor;

float band(float value, float width) {
  return 1. - smoothstep(width, width + .018, abs(value));
}

vec3 rotateX(vec3 p, float a) {
  float s = sin(a), c = cos(a);
  return vec3(p.x, c * p.y + s * p.z, c * p.z - s * p.y);
}

vec3 rotateY(vec3 p, float a) {
  float s = sin(a), c = cos(a);
  return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

vec3 finish(vec3 p) {
  float a = atan(p.z, p.x);
  float index = uPose.z;
  float phase = index * .79;
  float glaze, inlay;
  if (uPose.y < .5) {
    // Sloping topographic ridges.
    float flow = p.y + .26 * sin(3. * a + phase) + .13 * cos(5. * p.z);
    inlay = band(sin(flow * (8. + mod(index, 4.))), .14);
    glaze = smoothstep(-.22, .05, flow);
  } else if (uPose.y < 1.5) {
    // Intersecting glass fractures.
    float fault = sin(a * 5. + p.y * 4. + phase) * sin(p.y * 14. - p.x * 3.);
    inlay = band(fault, .07) * smoothstep(.14, .6, abs(p.y));
    glaze = smoothstep(-.17, .2, sin(a * 5. + phase) + p.y);
  } else if (uPose.y < 2.5) {
    // An offset helix.
    float helix = a * 4. + p.y * 10. + phase + 2. * p.z * p.y;
    inlay = band(sin(helix), .11) * smoothstep(-.8, -.42, p.y);
    glaze = .5 + .5 * cos(helix + .4);
  } else if (uPose.y < 3.5) {
    // Staggered inlaid lozenges.
    vec2 cell = fract(vec2(a * 1.59155 + p.y * 2., p.y * 5. + phase)) - .5;
    float diamond = abs(cell.x) + abs(cell.y);
    inlay = band(diamond - .25, .045);
    glaze = smoothstep(.14, .4, diamond);
  } else if (uPose.y < 4.5) {
    // A diagonal twill.
    float warp = sin(a * 12. + p.y * 7. + phase);
    float weft = sin(a * 8. - p.y * 15. + phase);
    inlay = band(warp, .10) * smoothstep(.18, .6, weft);
    glaze = .46 + .36 * warp * weft;
  } else {
    // Feldspar ridges around an off-centre axis.
    float latitude = dot(p, normalize(vec3(.55, .67, -.52)));
    inlay = band(sin(latitude * 17. + p.x * p.z * 3. + phase), .12);
    glaze = smoothstep(-.35, .5, latitude + .18 * cos(a * 4.));
  }
  float grain = fract(sin(dot(floor(p * 164.), vec3(127.1, 113.7, 78.233))) * 43758.5453);
  return mix(mix(uBase.rgb, uEnamel.rgb, .24 + .69 * glaze), uInlay.rgb, .74 * inlay)
    * (.95 + .10 * grain);
}

void main() {
  vec2 d = (FlutterFragCoord().xy - uFrame.xy) / uFrame.z;
  float rr = dot(d, d);
  if (rr >= 1.) {
    fragColor = vec4(0.);
    return;
  }
  vec3 n = vec3(d.x, -d.y, sqrt(1. - rr));
  vec3 world = rotateX(n, uFrame.w);
  vec3 facing = rotateX(vec3(0., 0., 1.), uFrame.w);
  vec3 material = finish(rotateY(world, -uPose.x));
  vec3 key = normalize(vec3(-2.4, 3.2, 3.4));
  vec3 fill = normalize(vec3(2.6, -1.4, 1.8));
  vec3 rim = normalize(vec3(2.1, -.9, -1.7));
  float diffuse = .21 + .66 * max(0., dot(world, key)) + .19 * max(0., dot(world, fill));
  vec3 reflected = reflect(-facing, world);
  float soft = pow(max(0., dot(reflected, key)), 14.);
  float windowEdge = pow(max(0., dot(reflected, key)), 94.)
    * smoothstep(-.19, -.17, reflected.x) * (1. - smoothstep(-.08, -.06, reflected.x));
  float glaze = pow(1. - n.z, 2.4);
  vec3 light = vec3(1., .87, .68) * (.39 * soft + .55 * windowEdge)
    + vec3(.40, .62, .88) * (.15 * pow(max(0., dot(reflected, fill)), 7.)
    + .23 * max(0., dot(world, rim)) * glaze) + .035 * glaze;
  float alpha = (1. - smoothstep(1. - 1.8 / uFrame.z, 1., rr)) * uPose.w;
  fragColor = vec4(clamp(material * diffuse + light, 0., 1.) * alpha, alpha);
}
