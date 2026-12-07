// SPDX-License-Identifier: Apache-2.0
// Sampling adapted from AndroidLiquidGlass (Copyright 2025 Kyant) and
// HarmonyOSLiquidGlass (Copyright 2026 Liugt). OpenTabs draws only the
// perimeter and takes glyph coverage from an independent ArkUI layer.
#pragma once

namespace opentabs {
constexpr char kQuad[] = R"glsl(#version 300 es
out vec2 relative;
void main() {
    vec2 vertex = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    gl_Position = vec4(vertex * 2.0 - 1.0, 0.0, 1.0);
    relative = (vertex - 0.5) * vec2(1.0, -1.0);
}
)glsl";

constexpr char kPrism[] = R"glsl(#version 300 es
precision highp float;
in vec2 relative;
uniform sampler2D scenery;
uniform sampler2D lettering;
uniform vec4 footprint; // crop-relative origin of the lens center, width and height
uniform vec4 mapping;   // horizontal offset, inverse row scales, pixels per vp
uniform vec4 profile;   // band, displacement, separation, reciprocal magnification
uniform bool swapRB;
out vec4 overlay;

vec4 fetchScene(vec2 location) {
    vec4 texel = textureLod(scenery, location / vec2(textureSize(scenery, 0)), 0.0);
    return swapRB ? texel.bgra : texel;
}

vec4 spectrum(vec2 pivot, vec2 interval) {
    vec4 a = fetchScene(pivot + interval * 3.0);
    vec4 b = fetchScene(pivot + interval * 2.0);
    vec4 c = fetchScene(pivot + interval);
    vec4 d = fetchScene(pivot);
    vec4 e = fetchScene(pivot - interval);
    vec4 f = fetchScene(pivot - interval * 2.0);
    vec4 g = fetchScene(pivot - interval * 3.0);
    float opacity = (a.a + b.a + c.a + d.a + e.a + f.a + g.a) / 7.0;
    vec3 filtered = vec3((2.0 * (a.r + b.r + c.r) + g.r) / 7.0,
                         (b.g + 2.0 * (c.g + d.g + e.g)) / 7.0,
                         (e.b + f.b + g.b) / 3.0);
    return vec4(min(filtered, vec3(opacity)), opacity);
}

float glyph(vec2 coord) {
    if (any(greaterThan(abs(coord - 0.5), vec2(0.5)))) return 0.0;
    return textureLod(lettering, coord, 0.0).a;
}

void main() {
    vec2 extent = footprint.zw * 0.5;
    vec2 location = relative * footprint.zw;
    float cap = min(extent.x, extent.y);
    vec2 spine = extent - cap;
    vec2 radial = location - clamp(location, -spine, spine);
    float inset = cap - length(radial);
    // Never put a sharp copy of the content over the native frosted center.
    if (inset <= 0.0 || inset >= profile.x) {
        overlay = vec4(0.0);
        return;
    }

    float fade = 1.0 - smoothstep(0.0, profile.x, inset);
    float arc = 1.0 - inset / profile.x;
    vec2 inward = -radial / max(length(radial), 0.0001);
    vec2 shift = inward * profile.y * (1.0 - sqrt(max(0.0, 1.0 - arc * arc)));
    vec2 focus = footprint.xy + (location + shift) * profile.w;
    vec2 spacing = shift * (4.0 * relative.x * relative.y * profile.z / 3.0);
    vec4 transmitted = spectrum(focus, spacing);

    vec2 labelSize = vec2(textureSize(lettering, 0));
    vec2 labelPoint = (location + vec2(mapping.x, 0.0)) * mapping.yz;
    float halfBar = labelSize.y * 0.5;
    float side = max(abs(labelPoint.x) - max(0.0, labelSize.x * 0.5 - halfBar), 0.0);
    float backing = smoothstep(-1.0, 1.0, halfBar - length(vec2(side, labelPoint.y)));
    transmitted *= (1.0 - 0.38 * backing) * fade;

    vec2 origin = 0.5 + labelPoint / labelSize;
    vec2 spread = location / max(1.0, length(location)) / labelSize
        * mapping.w * profile.z * (0.65 + 0.55 * fade);
    vec3 coverage = vec3(glyph(origin + spread), glyph(origin), glyph(origin - spread));
    // Subtract neutral coverage: the real opaque row is already above the surface.
    coverage -= min(coverage.r, min(coverage.g, coverage.b));
    vec4 halo = vec4(coverage, max(coverage.r, max(coverage.g, coverage.b))) * (0.55 * fade);
    overlay = (halo + transmitted * (1.0 - halo.a)) * smoothstep(0.0, 1.0, inset);
}
)glsl";
}
