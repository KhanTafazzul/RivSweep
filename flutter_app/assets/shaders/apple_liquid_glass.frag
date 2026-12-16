#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uTexSize;    // logical backdrop size (width, height)
uniform vec4 uRect;       // originX, originY in backdrop, width, height (logical px)
uniform vec4 uGlassColor; // r, g, b, a
uniform vec4 uParams;     // cornerRadius, centerRefractPx, borderRefractPx, dispersion
uniform vec4 uEdgeParams; // blurPx, lightIntensity, ambientStrength, highBrightness

uniform sampler2D uBackgroundTex;

out vec4 fragColor;

float sdfSquircle(vec2 p, vec2 halfSize, float radius) {
  float r = min(radius, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - halfSize + r;
  vec2 maxQ = max(q, 0.0);
  return min(max(q.x, q.y), 0.0) + length(maxQ) - r;
}

// Smooth analytic normal pointing outward from rounded boundary
vec2 squircleNormal(vec2 p, vec2 halfSize, float radius) {
  const float eps = 1.5;
  float dx = sdfSquircle(p + vec2(eps, 0.0), halfSize, radius) -
             sdfSquircle(p - vec2(eps, 0.0), halfSize, radius);
  float dy = sdfSquircle(p + vec2(0.0, eps), halfSize, radius) -
             sdfSquircle(p - vec2(0.0, eps), halfSize, radius);
  vec2 g = vec2(dx, dy);
  float len = length(g);
  return len > 1e-4 ? g / len : vec2(0.0, 0.0);
}

vec4 sampleSoft(vec2 pixelCoord, vec2 invTex, float blurPx) {
  vec2 uv = clamp(pixelCoord * invTex, vec2(0.001), vec2(0.999));
  if (blurPx <= 0.15) {
    return texture(uBackgroundTex, uv);
  }
  vec2 d = blurPx * invTex;
  vec4 acc = texture(uBackgroundTex, uv) * 0.44;
  acc += texture(uBackgroundTex, clamp(uv + vec2(d.x, 0.0), vec2(0.001), vec2(0.999))) * 0.14;
  acc += texture(uBackgroundTex, clamp(uv - vec2(d.x, 0.0), vec2(0.001), vec2(0.999))) * 0.14;
  acc += texture(uBackgroundTex, clamp(uv + vec2(0.0, d.y), vec2(0.001), vec2(0.999))) * 0.14;
  acc += texture(uBackgroundTex, clamp(uv - vec2(0.0, d.y), vec2(0.001), vec2(0.999))) * 0.14;
  return acc;
}

void main() {
  vec2 localCoord = FlutterFragCoord().xy;
  vec2 halfSize = max(uRect.zw * 0.5, vec2(1.0));
  vec2 localP = localCoord - halfSize;

  float cornerRadius = uParams.x;
  float sd = sdfSquircle(localP, halfSize, cornerRadius);

  // Crisp edge antialiasing
  float alphaMask = 1.0 - smoothstep(-1.0, 0.4, sd);
  if (alphaMask < 0.005) {
    fragColor = vec4(0.0);
    return;
  }

  float minHalf = min(halfSize.x, halfSize.y);
  float centerRefractPx = min(uParams.y, minHalf * 0.25);
  float borderRefractPx = min(uParams.z, minHalf * 0.48);
  float dispersion = uParams.w;

  float blurPx = uEdgeParams.x;
  float lightIntensity = uEdgeParams.y;
  float ambientStrength = uEdgeParams.z;
  float highBrightness = uEdgeParams.w;

  vec2 invTex = 1.0 / max(uTexSize, vec2(1.0));
  vec2 grad = squircleNormal(localP, halfSize, cornerRadius);

  // 1) Center convex optical lens dome (noticeable smooth magnification across interior)
  vec2 normLocal = clamp(localP / halfSize, vec2(-1.0), vec2(1.0));
  float radialSq = dot(normLocal, normLocal);
  float domeCurve = max(1.0 - 0.35 * radialSq, 0.0);
  // Radial magnification + gentle lens barrel bend visible across straight roads/grids in center
  vec2 centerDisp = -normLocal * centerRefractPx * (0.45 + 0.95 * domeCurve);

  // 2) Stronger Border & Corner meniscus refraction (strictly > center refraction, clamped to half-width!)
  float rimBand = clamp(minHalf * 0.68, 12.0, 36.0);
  float distFromRim = clamp(-sd / rimBand, 0.0, 1.0);
  float meniscus = pow(1.0 - distFromRim, 1.85);
  // Corner curvature amplification: rounded corners bend background geometry cleanly without inverting
  float cornerBoost = 1.0 + 0.65 * clamp(abs(grad.x * grad.y) * 2.4, 0.0, 1.0);
  vec2 borderDisp = -grad * borderRefractPx * meniscus * cornerBoost;

  vec2 screenCoord = uRect.xy + localCoord;
  vec2 samplePx = screenCoord + centerDisp + borderDisp;

  // Optical chromatic dispersion concentrated cleanly along refracted borders & corners
  float dispStrength = dispersion * (0.15 + 1.75 * meniscus * cornerBoost);
  vec2 rPx = samplePx + (borderDisp + centerDisp * 0.25) * dispStrength;
  vec2 bPx = samplePx - (borderDisp + centerDisp * 0.25) * dispStrength;

  float r = sampleSoft(rPx, invTex, blurPx).r;
  vec4 gCol = sampleSoft(samplePx, invTex, blurPx);
  float b = sampleSoft(bPx, invTex, blurPx).b;
  vec3 refracted = vec3(r, gCol.g, b);

  // Crystal clarity + subtle body glass tint (never obscures bent border lines)
  float luma = dot(refracted, vec3(0.299, 0.587, 0.114));
  refracted = clamp(mix(vec3(luma), refracted, highBrightness > 0.5 ? 1.15 : 1.36), 0.0, 1.0);
  vec3 tinted = mix(refracted, uGlassColor.rgb, uGlassColor.a);

  // 3) Delicate 2.2px crystalline Fresnel edge catchlight (never a thick bright white halo)
  float bevelBand = clamp(1.0 - smoothstep(0.0, 2.2, -sd), 0.0, 1.0);
  vec2 lightDir = normalize(vec2(-0.7071, -0.7071));
  float mainSpec = max(0.0, dot(grad, lightDir));
  float bounceSpec = max(0.0, dot(grad, -lightDir)) * 0.60;
  float fresnel = clamp(
      (pow(mainSpec + bounceSpec, 1.5) * lightIntensity + ambientStrength * 0.25) *
          bevelBand * (0.80 + 0.35 * cornerBoost),
      0.0,
      0.38
  );

  float innerSheen = max(0.0, 0.5 - 0.5 * dot(normLocal, lightDir)) * 0.035;
  vec3 causticColor = mix(vec3(1.0), clamp(refracted * 1.6 + 0.18, 0.0, 1.0), 0.55);
  vec3 finalRgb = clamp(tinted + causticColor * fresnel + vec3(innerSheen), 0.0, 1.0);

  fragColor = vec4(finalRgb * alphaMask, alphaMask);
}
