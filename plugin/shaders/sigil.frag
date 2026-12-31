#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float time; float busy; float drawn;
  float pen; float px; float pad; float swell;
  vec4 one; vec4 two; vec4 three; vec4 spark;
};
// Units are the mark's own: 54 by 52. How far this point is from a stroke, and how far along the stroke.
void leg(vec2 p, vec2 a, vec2 b, float from, inout float d, inout float at) {
  vec2 way = b - a;
  float l = length(way), t = clamp(dot(p - a, way) / (l * l), 0.0, 1.0), e = distance(p, a + way * t);
  if (e < d) { d = e; at = from + t * l; }
}
float ink(float d, float at, float whole) { return (1.0 - smoothstep(pen - px * 0.6, pen + px * 0.6, d)) * (1.0 - smoothstep(whole * drawn - 0.5, whole * drawn + 0.5, at - 0.5)); }
// A light with a tail that goes round and round.
float beam(float at, float whole, float head, float tail) { float back = mod(head * whole - at, whole); return exp(-back / tail); }
void main() {
  vec2 p = qt_TexCoord0 * (vec2(54.0, 52.0) + 2.0 * pad) - pad;
  float a = 1e3, b = 1e3, c = 1e3, u = 0.0, v = 0.0, w = 0.0;
  leg(p, vec2(34, 50), vec2(52, 50), 0.0, a, u); leg(p, vec2(52, 50), vec2(52, 2), 18.0, a, u); leg(p, vec2(52, 2), vec2(2, 2), 66.0, a, u);
  leg(p, vec2(2, 2), vec2(2, 50), 116.0, a, u); leg(p, vec2(2, 50), vec2(27, 50), 164.0, a, u); leg(p, vec2(27, 50), vec2(27, 43), 189.0, a, u);
  leg(p, vec2(38, 10), vec2(44, 10), 0.0, b, v); leg(p, vec2(44, 10), vec2(44, 42), 6.0, b, v); leg(p, vec2(44, 42), vec2(10, 42), 38.0, b, v);
  leg(p, vec2(10, 42), vec2(10, 10), 72.0, b, v); leg(p, vec2(10, 10), vec2(27, 10), 104.0, b, v); leg(p, vec2(27, 10), vec2(27, 3), 121.0, b, v);
  leg(p, vec2(3, 26), vec2(9, 26), 0.0, c, w);
  float body = max(max(ink(a, u, 196.0), ink(b, v, 128.0)), ink(c, w, 6.0) * step(0.6, drawn));
  // The colours stand across the mark and turn around it while it works.
  vec2 o = (p - vec2(27, 26)) / vec2(54, 52);
  float turn = 6.2831853, way = atan(o.y, o.x) / turn;
  vec3 k = pow(0.5 + 0.5 * cos(turn * (way + time - vec3(0.62, 0.95, 0.28))), vec3(1.4));
  vec3 color = (one.rgb * k.x + two.rgb * k.y + three.rgb * k.z) / (k.x + k.y + k.z);
  float lit = max(beam(u, 196.0, fract(time * 2.0), 26.0) * step(a, b), beam(v, 128.0, fract(1.0 - time * 3.0 + 0.4), 18.0) * step(b, a)) * busy;
  color = mix(color, spark.rgb, clamp(lit * 0.9, 0.0, 1.0));
  float near = min(a, min(b, c));
  float halo = exp(-max(near - pen, 0.0) / 2.6) * (0.10 + 0.34 * lit + 0.22 * swell) * smoothstep(0.0, 1.0, drawn) * smoothstep(0.0, pad * 0.6, min(min(p.x + pad, 54.0 + pad - p.x), min(p.y + pad, 52.0 + pad - p.y)));
  float alpha = body + (1.0 - body) * halo;
  fragColor = vec4(color * alpha, alpha) * qt_Opacity;
}
