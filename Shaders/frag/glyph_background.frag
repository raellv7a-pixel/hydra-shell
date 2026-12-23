#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float cornerRadius;
    float uiScale;
    float time;
    vec2 pointer;
    float pointerEnergy;
    vec2 trail;
    float trailEnergy;
    vec2 tapPoint;
    float tapAge;
    vec4 glowColor;
    vec4 shapeColor;
};

layout(binding = 1) uniform sampler2D atlasTexture;

const float ATLAS_GRID = 6.0;
const float CELL_WIDTH = 9.0;
const float CELL_HEIGHT = 13.0;
const float TAU = 6.283185307179586;
const vec2 FLOW_PERIOD = vec2(190.0, 178.0);
const vec2 FLOW_DRIFT = vec2(-21.0, 21.0);

float hash21(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float safeAngle(vec2 d) {
    return (abs(d.x) + abs(d.y) > 1e-5) ? atan(d.y, d.x) : 0.0;
}

// Periodic fluid light: one peak per 190x178 period.
float fluidField(vec2 p) {
    vec2 q = mod(p - FLOW_DRIFT * time, FLOW_PERIOD) / FLOW_PERIOD * TAU;
    vec2 warp = vec2(
        sin(q.y + time * 0.55) + 0.5 * sin(q.y * 2.0 - time * 0.35 + 1.3),
        sin(q.x + time * 0.47) + 0.5 * sin(q.x * 2.0 + time * 0.29 + 2.1)
    );
    q += vec2(0.42, 0.36) * warp;
    return 0.5 + 0.25 * cos(q.x + 0.55 * sin(q.y + time * 0.6)) + 0.25 * cos(q.y + 0.45 * sin(q.x - time * 0.35));
}

float softBlob(vec2 p, vec2 center, float radius, float seed) {
    vec2 d = p - center;
    float dist = length(d);
    float angle = safeAngle(d);
    float wobble = 0.13 * sin(3.0 * angle + time * 2.1 + seed)
                 + 0.07 * sin(5.0 * angle - time * 1.7 + seed * 1.9);
    float r = radius * max(0.45, 1.0 + wobble);
    float q = dist / max(r, 0.001);
    float body = 1.0 - smoothstep(0.0, 1.0, q);
    return body * body;
}

float waveRadius(float age) {
    float t = clamp(age, 0.0, 4.0);
    return 563.4146 * t / (1.0 + 0.707317 * t);
}

float waveRing(vec2 p, vec2 center, float radius, float age, float seed) {
    if (age <= 0.0 || radius <= 0.01)
        return 0.0;
    vec2 d = p - center;
    float dist = length(d);
    float angle = safeAngle(d);
    float wobble = 0.15 * sin(3.0 * angle + age * 2.1 + seed)
                 + 0.08 * sin(5.0 * angle - age * 1.4 + seed * 1.8)
                 + 0.04 * sin(7.0 * angle + age * 0.9 + seed * 2.7);
    float outer = radius * (1.0 + wobble);
    float s = dist - outer;
    float thickness = max(38.0, radius * 0.23);
    float inward = clamp(1.0 + s / thickness, 0.0, 1.0);
    inward = pow(inward, 1.5);
    float aa = 1.5;
    float outerEdge = 1.0 - smoothstep(-aa, aa, s);
    return inward * outerEdge;
}

float roundedMask(vec2 p, vec2 size, float radius) {
    float r = clamp(radius, 0.0, min(size.x, size.y) * 0.5);
    vec2 q = abs(p - size * 0.5) - (size * 0.5 - vec2(r));
    float sd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return 1.0 - smoothstep(-0.75, 0.75, sd);
}

void main() {
    vec2 size = max(itemSize, vec2(1.0));
    vec2 p = qt_TexCoord0 * size;

    float mask = roundedMask(p, size, cornerRadius);
    if (mask <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    // Resting fluid field: periodic drifting sine peaks, woken by pointer energy.
    float resting = fluidField(p);
    float wake = clamp(pointerEnergy, 0.0, 1.0);
    float hoverRadius = max(56.0, min(size.x, size.y) * 0.44);
    float hoverField = wake > 0.001 ? softBlob(p, pointer, hoverRadius, 2.3) * wake : 0.0;
    float trailField = trailEnergy > 0.001 ? softBlob(p, trail, hoverRadius * 0.82, 6.1) * trailEnergy : 0.0;

    // Tap waves: second wave +0.3s and weaker, both gone by 4s.
    float wave1 = 0.0;
    float wave2 = 0.0;
    if (tapAge >= 0.0 && tapAge <= 4.0) {
        float fade = 1.0 - smoothstep(1.0, 4.0, tapAge);
        wave1 = waveRing(p, tapPoint, waveRadius(tapAge), tapAge, 1.3) * fade;
        float secondAge = tapAge - 0.3;
        if (secondAge > 0.0)
            wave2 = waveRing(p, tapPoint, waveRadius(secondAge), secondAge, 4.7) * fade * 0.58;
    }
    float waveReveal = clamp(wave1 + wave2, 0.0, 1.0);

    // Pointer energy wakes the whole field, plus a local hover accent.
    float fieldSignal = resting * (0.78 + 0.28 * wake);
    float fieldReveal = smoothstep(0.34, 0.79, fieldSignal);
    float trailReveal = smoothstep(0.06, 0.72, trailField);

    // Fixed 9x13 (scaled) cells, 11px glyph atlas, stable random glyph per cell.
    vec2 cellSize = vec2(CELL_WIDTH, CELL_HEIGHT) * max(uiScale, 0.05);
    vec2 cellCoord = p / cellSize;
    vec2 cell = floor(cellCoord);
    vec2 cellUv = clamp(fract(cellCoord), vec2(0.0), vec2(0.999));
    float cellSeed = hash21(cell + vec2(0.37, 5.11));
    float glyphIndex = floor(cellSeed * 36.0);

    // Rare per-cell mutations with individual periods.
    float period = mix(7.0, 19.0, hash21(cell + vec2(8.3, 1.9)));
    float epoch = floor(time / period + cellSeed * 7.0);
    if (hash21(cell + vec2(epoch * 1.31, epoch * 0.73 + 11.7)) > 0.72)
        glyphIndex = floor(hash21(cell + vec2(epoch * 1.61 + 17.0, 4.9)) * 36.0);
    glyphIndex = clamp(glyphIndex, 0.0, 35.0);

    float col = mod(glyphIndex, ATLAS_GRID);
    float row = floor(glyphIndex / ATLAS_GRID);
    vec2 atlasUv = (vec2(col, row) + cellUv) / ATLAS_GRID;
    float glyph = texture(atlasTexture, atlasUv).a;

    // Light is made of glyphs; resting/trail ink gets mPrimary, waves mOnSurface.
    float restWeight = fieldReveal * (0.46 + 0.08 * wake);
    float trailWeight = max(trailReveal * 0.80, hoverField * 0.95);
    vec3 restInk = mix(shapeColor.rgb, glowColor.rgb, 0.42);
    vec3 trailInk = mix(shapeColor.rgb, glowColor.rgb, 0.62);
    float inkWeight = max(restWeight, trailWeight);
    float inkMix = restWeight + trailWeight;
    vec3 ink = inkMix > 1e-4 ? (restInk * restWeight + trailInk * trailWeight) / inkMix : restInk;

    float waveWeight = sqrt(waveReveal) * 0.98;
    ink = mix(ink, shapeColor.rgb, waveReveal);
    float glyphStrength = clamp(max(inkWeight, waveWeight), 0.0, 0.92);
    float glyphAlpha = glyphStrength * glyph * shapeColor.a;

    // Premultiplied compositing; solid wash capped at 0.20.
    float wash = min(0.20, resting * (0.026 + 0.014 * wake) + trailField * 0.07 + hoverField * 0.09 + waveReveal * 0.18) * glowColor.a;
    vec3 rgb = glowColor.rgb * wash;
    float alpha = wash;

    rgb = ink * glyphAlpha + rgb * (1.0 - glyphAlpha);
    alpha = glyphAlpha + alpha * (1.0 - glyphAlpha);

    fragColor = vec4(rgb * mask, alpha * mask) * qt_Opacity;
}
