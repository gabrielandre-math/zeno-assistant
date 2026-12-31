#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 spot;
layout(location = 1) out vec2 seat;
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
void main() {
  gl_Position = qt_Matrix * qt_Vertex;
  spot = qt_MultiTexCoord0 * (size + 2.0 * pad) - pad;
  // Where this corner lands in the window: moves and scales need no bookkeeping.
  vec2 ndc = gl_Position.xy / gl_Position.w;
  seat = vec2(ndc.x * 0.5 + 0.5, 0.5 + 0.5 * ndc.y * flip);
}
