#version 440
// A picture much larger than its place, drawn small and still sharp: four samples in each pixel, each from a finer
// level than the one the card would pick, and the corners cut in the same pass at the size it has on the screen.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float trim; float curve; vec2 grow; };
layout(binding = 1) uniform sampler2D art;
void main() {
  // The quad is a pixel wider on each side, so that the last one is a fraction and not a cut.
  vec2 at = (qt_TexCoord0 - 0.5) * (1.0 + grow), uv = 0.5 + at * (1.0 - trim), x = dFdx(uv), y = dFdy(uv);
  vec2 in_ = clamp(0.5 - (abs(at) - 0.5) / max(fwidth(at), vec2(0.00001)), 0.0, 1.0);
  vec4 c = texture(art, uv + 0.125 * x + 0.375 * y, -1.0) + texture(art, uv - 0.125 * x - 0.375 * y, -1.0)
         + texture(art, uv + 0.375 * x - 0.125 * y, -1.0) + texture(art, uv - 0.375 * x + 0.125 * y, -1.0);
  float edge = in_.x * in_.y;
  if (curve > 0.0) {
    vec2 q = abs(at) - (0.5 - curve);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - curve;
    edge *= clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
  }
  fragColor = c * 0.25 * edge * qt_Opacity;
}
