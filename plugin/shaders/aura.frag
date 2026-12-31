#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float time; float power; float corner;
  vec2 size; float reach; float px;
  vec4 one; vec4 two; vec4 three;
};
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
  vec2 p = (qt_TexCoord0 - 0.5) * size;
  float deep = -box(p, size * 0.5, corner);
  float turn = 6.2831853, way = atan(p.y / size.y, p.x / size.x) / turn;
  // Three neighbours of the accent go around, and the light itself goes around the other way.
  vec3 w = pow(0.5 + 0.5 * cos(turn * (way + time - vec3(0.0, 0.3333, 0.6667))), vec3(1.5));
  vec3 color = (one.rgb * w.x + two.rgb * w.y + three.rgb * w.z) / (w.x + w.y + w.z);
  float flow = 0.62 + 0.38 * cos(turn * (way - 2.0 * time));
  float glow = exp(-max(deep, 0.0) / reach) * 0.42 * flow;
  float rim = (1.0 - smoothstep(px * 1.1, px * 2.2, abs(deep - px))) * (0.45 + 0.55 * flow);
  float a = clamp(glow + rim, 0.0, 1.0) * power * smoothstep(-px, px, deep);
  fragColor = vec4(color * a, a) * qt_Opacity;
}
