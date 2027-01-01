#version 440
// What the mark lets out when it is pressed: light that goes into the glass of the panel from where it was touched, runs to
// the far corners as smoke and leaves a little of itself at the foot of it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix; float qt_Opacity;
  float age;    // 0 when it leaves, 1 when it has arrived
  float stay;   // how much of it is left in the glass
  float flow; float corner; float px; float ground; float power; float grain;
  vec2 size; vec2 from;
  vec4 deep; vec4 sea; vec4 rose; vec4 pale;
};
float hash(vec3 p) { p = fract(floor(p + 0.5) * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise(vec2 x, float z) {
  vec3 p = vec3(floor(x) + 60.0, floor(z)), f = vec3(fract(x), fract(z)); f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = mod(p.z, 256.0), b = mod(p.z + 1.0, 256.0);
  vec4 m = vec4(hash(vec3(p.xy, a)), hash(vec3(p.xy + vec2(1, 0), a)), hash(vec3(p.xy + vec2(0, 1), a)), hash(vec3(p.xy + 1.0, a)));
  vec4 n = vec4(hash(vec3(p.xy, b)), hash(vec3(p.xy + vec2(1, 0), b)), hash(vec3(p.xy + vec2(0, 1), b)), hash(vec3(p.xy + 1.0, b)));
  m = mix(m, n, f.z); vec2 r = mix(m.xz, m.yw, f.x); return mix(r.x, r.y, f.y) - 0.5;
}
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
  vec2 at = qt_TexCoord0 * size, p = at - from, x = at / grain; float k = grain / 210.0;
  float inside = -box(at - 0.5 * size, 0.5 * size, corner), cover = clamp(0.5 + inside / px, 0.0, 1.0);
  vec2 w = vec2(noise(x, flow), noise(x + vec2(19.0, 8.0), flow)); w += 0.5 * vec2(noise(x * 2.1 + w * 1.5, flow * 1.6), noise(x * 2.1 + w * 1.5 + 31.0, flow * 1.6));
  float m = noise(x * 0.8 + w * 1.3 + vec2(5.0, 27.0), flow * 0.8);
  // The front runs ahead and a long tail follows it.
  float far = length(vec2(max(from.x, size.x - from.x), max(from.y, size.y - from.y))) + 120.0 * k, out_ = 1.0 - pow(1.0 - age, 2.4);
  float d = length(p + w * (70.0 + 150.0 * out_) * k) - far * out_, wide = (26.0 + 90.0 * out_) * k;
  float front = exp(-pow(d / (d > 0.0 ? wide * 0.55 : wide * 2.6), 2.0)), left = pow(1.0 - age, 1.25) * smoothstep(0.0, 0.06, age);
  // What stays lies low, near where it came from, and goes on moving.
  vec2 q = (p + w * 150.0 * k) / vec2(size.x * 0.46, size.y * 0.34); float pool = exp(-dot(q, q)) * stay * (0.75 + 0.9 * m);
  vec3 hue = mix(rose.rgb, sea.rgb, smoothstep(-0.16, 0.16, m)), head = mix(hue, pale.rgb, smoothstep(-wide * 0.9, wide * 0.4, d) * mix(0.55, 0.15, ground));
  float a = front * left * power * mix(0.46, 0.40, ground), b = clamp(pool, 0.0, 1.0) * power * mix(0.34, 0.24, ground);
  vec3 c = (head * a + mix(hue, deep.rgb, 0.25 + 0.5 * smoothstep(0.1, -0.2, m)) * b) / max(a + b, 1e-4);
  // The edge of the glass carries it farther than the middle does.
  float rim = (1.0 - smoothstep(px * 1.0, px * 2.4, abs(inside - px))) * (front * left * 0.9 + pool * 0.35) * power;
  a = clamp(a + b, 0.0, 1.0); c = mix(c, mix(hue, pale.rgb, 0.5), clamp(rim, 0.0, 1.0)); a = clamp(a + rim * 0.8, 0.0, 1.0) * cover;
  // Over the dark it is light, which adds to what is behind; over a pale page it can only colour it.
  fragColor = vec4(c * a, a * mix(0.35, 1.0, ground)) * qt_Opacity;
}
