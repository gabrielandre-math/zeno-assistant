#version 440
layout(location = 0) in vec2 spot;
layout(location = 1) in vec2 seat;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float bow; float curve; float pad;
  vec2 size; float bezel; float bend;
  float fringe; float lens; float flip; float shade;
  float soft; float drop; float px; float dull;
  vec4 tint; vec4 shine; vec4 line;
  vec4 place; vec4 crop;
  vec2 spread; float tone;
};
layout(binding = 1) uniform sampler2D behind;

// Signed distance to a box whose corners follow |x|^n + |y|^n, and the way out of it.
float box(vec2 p, vec2 at, out vec2 out_) {
  vec2 half_ = size * 0.5, c = p - at - half_, s = vec2(c.x < 0.0 ? -1.0 : 1.0, c.y < 0.0 ? -1.0 : 1.0);
  vec2 q = abs(c) - half_ + bow;
  if (q.x > 0.0 && q.y > 0.0) {
    float len = pow(pow(q.x, curve) + pow(q.y, curve), 1.0 / curve);
    vec2 g = pow(q / len, vec2(curve - 1.0));
    float gl = max(length(g), 1e-3);
    out_ = s * g / gl;
    return (len - bow) / gl;
  }
  out_ = q.x > q.y ? vec2(s.x, 0.0) : vec2(0.0, s.y);
  return max(q.x, q.y) - bow;
}

vec3 look(vec2 off) {
  vec2 scr = place.xy + (seat + off) * place.zw;
  // Past the end of the screen it comes back, like a mirror.
  scr = 1.0 - abs(1.0 - abs(scr));
  vec2 at = crop.xy + scr * crop.zw, e = spread * crop.zw;
  // Small mip levels show their squares; four of them half a step apart do not.
  return 0.25 * (texture(behind, at + e, dull).rgb + texture(behind, at - e, dull).rgb
    + texture(behind, at + vec2(e.x, -e.y), dull).rgb + texture(behind, at + vec2(-e.x, e.y), dull).rgb);
}

void main() {
  vec2 n, m;
  float d = box(spot, vec2(0.0), n);
  float cover = clamp(0.5 - d / px, 0.0, 1.0);

  // Shadow, outside only: under clear glass it would show as dirt.
  float far = box(spot, vec2(0.0, drop), m);
  float dark = shade * (1.0 - smoothstep(-soft, soft, far));
  vec4 c = vec4(0.0, 0.0, 0.0, dark * (1.0 - cover));

  if (cover > 0.0) {
    float deep = max(-d, 0.0);
    float s = clamp(1.0 - deep / bezel, 0.0, 1.0);
    vec4 g = tint;
    if (lens > 0.0) {
      // The edge is a quarter of a bow bar: flat inside, steep at the rim.
      float k = bend * (1.0 - sqrt(max(0.0, 1.0 - s * s)));
      vec2 unit = vec2(length(vec2(dFdx(seat.x), dFdy(seat.x))), length(vec2(dFdx(seat.y), dFdy(seat.y)))) / px;
      vec2 way = -n * k * unit;
      vec3 through = vec3(look(way * (1.0 - fringe)).r, look(way).g, look(way * (1.0 + fringe)).b);
      // As colourful and as bright as what the compositor blurs in the middle: one glass, one tone.
      through = clamp(mix(vec3(dot(through, vec3(0.2126, 0.7152, 0.0722))), through, 1.3) * tone, 0.0, 1.0);
      float ring = lens * s * s * (3.0 - 2.0 * s);
      g = tint + vec4(through * ring, ring) * (1.0 - tint.a);
    }
    // One line of light, a pixel wide with a faint second one. It comes along the diagonal: whole on the
    // four sides and on the two corners that face it, gone on the other two.
    float face = abs(dot(n, vec2(0.70711)));
    float lit = min(1.0, pow(face * 1.41421, 1.6));
    // On a screen with big pixels the second one would make the line look thick.
    float t = deep / px, faint = 0.36 * clamp((1.0 / px - 1.0) * 1.6, 0.0, 1.0);
    float thin = t < 1.5 ? mix(1.0, faint, clamp(t - 0.5, 0.0, 1.0)) : faint * clamp(2.5 - t, 0.0, 1.0);
    vec4 edge = line * clamp(1.5 - t, 0.0, 1.0);
    g = edge + g * (1.0 - edge.a);
    edge = shine * (lit * thin);
    g = edge + g * (1.0 - edge.a);
    c += g * cover;
  }
  fragColor = c * qt_Opacity;
}
