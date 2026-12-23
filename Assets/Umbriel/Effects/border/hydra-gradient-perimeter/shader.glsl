// Hydra multicolor gradient border — continuous sweep around the frame.
// Original native Umbriel border shader. Palette-enabled presets supply the
// colour stops through the cyclic umbriel_palette_at(); ring coverage comes
// from the compositor's own border sample so the gradient replaces the ring.
vec4 hydra_gradient(float t) {
  if (umbriel_palette_count > 0)
    return umbriel_palette_at(t);
  float blend = 0.5 + 0.5 * sin(t * 6.28318530718);
  return vec4(mix(vec3(0.40, 0.66, 1.00), vec3(0.96, 0.55, 0.38), blend), 1.0);
}

vec4 border(vec2 uv) {
  float t = atan(uv.y - 0.5, uv.x - 0.5) / 6.28318530718 + 0.5;
  vec4 tint = hydra_gradient(t);
  float shimmer = 0.90 + 0.10 * sin((t * 2.0 - umbriel_time * 0.18) * 6.28318530718);
  vec4 native = umbriel_sample(uv);
  float ring = clamp(native.a, 0.0, 1.0);
  float halo = exp(-max(umbriel_border_distance(uv), 0.0) * 0.35) * 0.18;
  float alpha = clamp(max(ring, halo), 0.0, 1.0) * tint.a;
  return vec4(tint.rgb * shimmer * alpha, alpha);
}
