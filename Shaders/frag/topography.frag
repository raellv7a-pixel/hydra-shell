#version 440
// Concept: Animate UI - original implementation.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float cornerRadius;
    float time;
    float intro;
    float density;
    float speed;
    float noiseScale;
    float peakHeight;
    vec4 tint;
    vec4 peak;
    vec4 wave0;
    vec4 wave1;
    vec4 wave2;
    vec4 wave3;
};

const float WAVE_LIFE = 2.6;
const float PEAK_RADIUS = 0.25;
const float MAJOR_WIDTH = 1.8;
const float MINOR_WIDTH = 0.85;
const float HALO_EDGE = 2.1;

vec2 hashGrad(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return vec2(fract((q.x + q.y) * q.z), fract((q.x + q.z) * q.y)) * 2.0 - 1.0;
}

float gradDot(vec2 ip, vec2 fp) {
    return dot(hashGrad(ip), fp);
}

// Gradient (Perlin-style) noise, quintic interpolation.
float gradNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = gradDot(i, f);
    float b = gradDot(i + vec2(1.0, 0.0), f - vec2(1.0, 0.0));
    float c = gradDot(i + vec2(0.0, 1.0), f - vec2(0.0, 1.0));
    float d = gradDot(i + vec2(1.0, 1.0), f - vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float reliefField(vec2 uv) {
    vec2 size = max(itemSize, vec2(1.0));
    float aspect = size.x / size.y;
    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * 2.0 * max(noiseScale, 0.05);
    float t = time * speed;
    vec2 drift = vec2(0.045, -0.028) * t;

    vec2 q = p * 1.15 + drift;
    vec2 warp = vec2(
        gradNoise(q * 0.85 + vec2(0.0, 2.7)),
        gradNoise(q * 0.85 + vec2(5.3, 1.1))
    );
    q += warp * 0.55;

    float n = gradNoise(q + drift * 0.6) * 0.70
            + gradNoise(q * 2.13 + vec2(7.1, 3.9) - drift * 0.35) * 0.30;
    return 0.5 + n * 0.82;
}

float peakLift(vec2 uv) {
    vec2 size = max(itemSize, vec2(1.0));
    vec2 d = (uv - peak.xy) * vec2(size.x / size.y, 1.0);
    return exp(-dot(d, d) / (PEAK_RADIUS * PEAK_RADIUS))
         * max(peak.z, 0.0) * peakHeight * 0.18;
}

float waveLift(vec2 uv, vec4 wave) {
    float age = wave.z;
    if (age < 0.0 || age >= WAVE_LIFE)
        return 0.0;
    vec2 size = max(itemSize, vec2(1.0));
    vec2 d = (uv - wave.xy) * vec2(size.x / size.y, 1.0);
    float phase = age / WAVE_LIFE;
    float k = 1.0 - phase;
    float ring = (length(d) - phase * 0.62) / 0.055;
    return exp(-ring * ring) * k * k * 0.13 * wave.w;
}

float roundedMask(vec2 p, vec2 size, float radius) {
    float r = clamp(radius, 0.0, min(size.x, size.y) * 0.5);
    vec2 q = abs(p - size * 0.5) - (size * 0.5 - vec2(r));
    float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return 1.0 - smoothstep(-0.75, 0.75, sd);
}

float stroke(float distPx, float widthPx) {
    float halfWidth = widthPx * 0.5;
    return 1.0 - smoothstep(halfWidth - 0.5, halfWidth + 0.5, distPx);
}

void main() {
    vec2 size = max(itemSize, vec2(1.0));
    vec2 uv = qt_TexCoord0;
    float mask = roundedMask(uv * size, size, cornerRadius);
    if (mask <= 0.0001) {
        fragColor = vec4(0.0);
        return;
    }

    float field = reliefField(uv) + peakLift(uv)
                + waveLift(uv, wave0) + waveLift(uv, wave1)
                + waveLift(uv, wave2) + waveLift(uv, wave3);
    field = clamp(field, 0.0, 1.0);

    float levels = clamp(density, 1.0, 16.0);
    // Nearest real curve (1..levels), avoiding a per-level loop.
    float curve = field * levels - 0.5;
    float index = clamp(floor(curve + 0.5), 0.0, levels - 1.0);
    float distPx = abs(curve - index) / max(fwidth(curve), 1e-5);

    // Every fifth real curve (5, 10, 15) is major.
    float major = 1.0 - step(0.5, mod(index + 1.0, 5.0));
    float minor = stroke(distPx, MINOR_WIDTH) * (1.0 - major);
    float majorLine = stroke(distPx, MAJOR_WIDTH) * major;
    float halo = (1.0 - smoothstep(MAJOR_WIDTH * 0.5, HALO_EDGE, distPx)) * major;

    // Lines stay quiet behind text and secondary behind the keys.
    float right = smoothstep(0.12, 0.88, uv.x);
    float leftAtten = mix(0.26, 1.0, right);
    float glowAtten = mix(0.16, 1.0, right);
    float reveal = clamp(intro, 0.0, 1.0);

    float wash = (0.008 + 0.013 * right) * reveal;
    float lineA = (minor * 0.34 + majorLine * 0.68) * leftAtten * reveal;
    float glowA = halo * 0.065 * glowAtten * reveal;
    float raw = lineA + glowA + wash;
    float keep = raw > 0.96 ? 0.96 / raw : 1.0;

    vec3 ink = mix(tint.rgb, mix(tint.rgb, vec3(1.0), 0.26),
                   clamp(majorLine * 0.9 + halo * 0.3, 0.0, 1.0));
    vec3 rgb = (ink * (lineA + glowA) + tint.rgb * wash) * keep * tint.a;
    float alpha = clamp(raw, 0.0, 0.96) * tint.a;

    fragColor = vec4(rgb, alpha) * mask * qt_Opacity;
}
