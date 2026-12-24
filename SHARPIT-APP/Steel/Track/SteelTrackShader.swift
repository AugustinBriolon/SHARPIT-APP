import Metal
import simd

/// The track's look, for every pixel: how far it is from the middle line of an arc. No path, no
/// stroke, no blur pass, three vertices a frame.
///
/// Compiled when the app starts rather than built with it: a `.metal` file asks every machine that
/// builds the app, CI included, for a toolchain Xcode no longer ships.
nonisolated enum SteelTrackShader {
    /// The uniforms, laid out as the shader reads them.
    struct Uniforms: Equatable {
        var middle: SIMD2<Float> = .zero
        var size: SIMD2<Float> = .zero
        var scale: Float = 3
        var angle: Float = 0
        var length: Float = 0
        var fold: Float = 0
        /// How much of the track is filled, from its left end.
        var filled: Float = 0
        var isDark: Float = 0
        /// How present the white bead is at the end of what is filled.
        var bead: Float = 0
        /// How many colours run along what is filled; none leaves it plain.
        var tints: Float = 0
        var rail: Float = 331
        /// Rounds the struct to the shader's own stride.
        var padding: Float = 0
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 mid; float2 size; float scale, theta, len, m, now, dark, bead, tints, rail; };
    struct V { float4 at [[position]]; };
    vertex V trackV(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); V o; o.at = float4(p * float2(2, -2) + float2(-1, 1), 0, 1); return o; }
    // Where a point falls: how far along the track (0 to 1), how far from its middle line, and the nearest point of that line.
    struct F { float u, d; float2 n; };
    static float2 onto(constant U &c, float s) { float a = c.theta * s; float sx = abs(a) < 1e-3 ? 1 - a * a / 6 : sin(a) / a, sy = abs(a) < 1e-3 ? a / 2 : (1 - cos(a)) / a; return c.mid + c.len * s * float2(sx, sy); }
    static F fall(constant U &c, float2 p, float hi) { float s; if (abs(c.theta) < 2e-3) s = (p.x - c.mid.x) / c.len; else { float R = c.len / c.theta; float2 v = p - float2(c.mid.x, c.mid.y + R); s = atan2(v.x, R > 0 ? -v.y : v.y) / abs(c.theta); }
      s = clamp(s, -0.5, hi - 0.5); float2 q = onto(c, s), e = p - q; float d = length(e); return { s + 0.5, d, d > 1e-4 ? e / d : float2(0, -1) }; }
    // The colour at a place of the track, blended between its two nearest slots.
    static float4 shade(constant float4 *tint, float n, float u) { float x = saturate(u) * (n - 1); int i = int(x), j = min(i + 1, int(n) - 1); return mix(tint[i], tint[j], fract(x)); }
    static void over(thread float4 &b, float3 c, float a) { b = float4(c * a + b.rgb * (1 - a), a + b.a * (1 - a)); }
    fragment float4 trackF(V in [[stage_in]], constant U &c [[buffer(0)]], constant float4 *tint [[buffer(1)]]) {
      float2 p = in.at.xy / c.scale; float k = c.scale;
      F f = fall(c, p, 1); if (f.d > 48) return float4(0);
      #define COV(x) saturate(0.5 - (x) * k)
      float4 o = float4(0); bool dark = c.dark > 0.5;
      bool lit = c.tints > 1; float half_ = lit ? 8.5 : 5;
      if (lit && c.now > 0) { F g = fall(c, p, c.now); float4 t = shade(tint, c.tints, g.u); over(o, t.rgb, t.a * (dark ? 0.34 : 0.26) * exp(-max(g.d - 8, 0.0) / 6.5)); }
      over(o, (dark ? float3(44, 44, 48) : float3(233, 234, 240)) / 255, COV(f.d - (lit ? 3.0 : 5.0)));
      if (c.now > 0) { F g = fall(c, p, c.now); float3 fill = (dark ? float3(180, 219, 42) : float3(141, 182, 0)) / 255;
        if (lit) { float4 t = shade(tint, c.tints, g.u); fill = mix(t.rgb, float3(1), 0.16 * saturate(1 - g.d / half_)); over(o, fill, t.a * COV(g.d - half_)); } else over(o, fill, COV(g.d - 5)); }
      float b = distance(p, onto(c, c.now - 0.5)); over(o, float3(0), 0.12 * c.bead * saturate(1 - (b - 9) / 5)); over(o, float3(1), c.bead * COV(b - 10)); over(o, (dark ? float3(180, 219, 42) : float3(141, 182, 0)) / 255, c.bead * COV(b - 6));
      return o;
    }
    """
}
