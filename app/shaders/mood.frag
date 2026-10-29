#version 460 core
// Mood mesh gradient: five soft blobs drifting on Lissajous paths. Keep the blob table in sync with
// lib/features/player/background/mood_layout.dart (the CustomPainter fallback draws the same picture).
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;      // drift phase, radians (the period is chosen on the Dart side from arousal)
uniform float uSpeed;     // motion 0..1 (arousal): widens the drift amplitude a little
uniform float uIntensity; // 0..1
uniform float uLoudness;  // 0..1, reserved hook (v1.1 "react to volume")
uniform vec3 uColor0;
uniform vec3 uColor1;
uniform vec3 uColor2;
uniform vec3 uColor3;
uniform vec3 uColor4;

out vec4 fragColor;

const float kFalloff = 0.65;

vec4 blob(vec2 frag, vec3 color, vec2 anchor, vec2 amp, vec2 freq, vec2 phase, float radius, float peak) {
  vec2 c = anchor + amp * (0.7 + 0.3 * uSpeed) * sin(uTime * freq + phase);
  float r = radius * uSize.y * (1.0 + 0.08 * uLoudness);
  float a = peak * uIntensity * clamp(1.0 - distance(frag, c * uSize) / (kFalloff * r), 0.0, 1.0);
  return vec4(color * a, a);
}

vec4 over(vec4 below, vec4 above) {
  return below * (1.0 - above.a) + above;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec4 o = vec4(0.0);
  o = over(o, blob(frag, uColor0, vec2(0.10, 0.12), vec2(0.18, 0.10), vec2(1.0, 2.0), vec2(0.0, 1.3), 0.70, 0.85));
  o = over(o, blob(frag, uColor1, vec2(0.95, 0.50), vec2(0.12, 0.16), vec2(2.0, 1.0), vec2(2.1, 0.4), 0.60, 0.70));
  o = over(o, blob(frag, uColor2, vec2(0.20, 0.95), vec2(0.20, 0.08), vec2(1.0, 3.0), vec2(4.0, 2.2), 0.55, 0.60));
  o = over(o, blob(frag, uColor3, vec2(0.75, 0.20), vec2(0.15, 0.12), vec2(3.0, 1.0), vec2(1.0, 5.0), 0.45, 0.55));
  o = over(o, blob(frag, uColor4, vec2(0.45, 0.65), vec2(0.18, 0.14), vec2(2.0, 2.0), vec2(3.3, 0.9), 0.45, 0.50));
  fragColor = o;
}
