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
        var riders: Float = 0
        var rail: Float = 331
        /// Rounds the struct to the shader's own stride.
        var padding: Float = 0
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 mid; float2 size; float scale, theta, len, m, now, dark, bead, riders, rail; };
    struct V { float4 at [[position]]; };
    vertex V trackV(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); V o; o.at = float4(p * float2(2, -2) + float2(-1, 1), 0, 1); return o; }
    constant float bentAt[12] = {0,.06,.16,.24,.36,.45,.58,.63,.70,.80,.90,1};
    constant float3 bent[12] = {float3(139,146,153),float3(116,121,127),float3(201,206,211),float3(122,128,135),float3(169,175,181),float3(110,116,122),float3(217,221,225),float3(244,246,247),float3(162,168,174),float3(119,125,132),float3(183,188,194),float3(139,146,153)};
    constant float flatAt[9] = {0,.10,.24,.38,.52,.66,.78,.90,1};
    constant float3 flat_[9] = {float3(139,146,153),float3(116,121,127),float3(201,206,211),float3(122,128,135),float3(169,175,181),float3(244,246,247),float3(162,168,174),float3(119,125,132),float3(183,188,194)};
    constant float3 warm[5] = {float3(204,150,43),float3(195,102,55),float3(148,77,122),float3(75,95,178),float3(50,126,191)};
    static float3 ramp(constant float *a, constant float3 *c, int n, float x) { x = saturate(x); int k = 1; while (k < n - 1 && a[k] < x) k++; return mix(c[k-1], c[k], saturate((x - a[k-1]) / (a[k] - a[k-1]))) / 255; }
    static float erf1(float x) { float t = tanh(x * (1.12838 + 0.1009 * x * x)); return t; }
    // Where a point falls: how far along the track (0 to 1), how far from its middle line, and the nearest point of that line.
    struct F { float u, d; float2 n; };
    static float2 onto(constant U &c, float s) { float a = c.theta * s; float sx = abs(a) < 1e-3 ? 1 - a * a / 6 : sin(a) / a, sy = abs(a) < 1e-3 ? a / 2 : (1 - cos(a)) / a; return c.mid + c.len * s * float2(sx, sy); }
    static F fall(constant U &c, float2 p, float hi) { float s; if (abs(c.theta) < 2e-3) s = (p.x - c.mid.x) / c.len; else { float R = c.len / c.theta; float2 v = p - float2(c.mid.x, c.mid.y + R); s = atan2(v.x, R > 0 ? -v.y : v.y) / abs(c.theta); }
      s = clamp(s, -0.5, hi - 0.5); float2 q = onto(c, s), e = p - q; float d = length(e); return { s + 0.5, d, d > 1e-4 ? e / d : float2(0, -1) }; }
    static void over(thread float4 &b, float3 c, float a) { b = float4(c * a + b.rgb * (1 - a), a + b.a * (1 - a)); }
    fragment float4 trackF(V in [[stage_in]], constant U &c [[buffer(0)]], constant float4 *rider [[buffer(1)]], texture2d<float> disc [[texture(0)]]) {
      float2 p = in.at.xy / c.scale; float k = c.scale; float mm = saturate(c.m);
      constexpr sampler smooth_(filter::linear, address::clamp_to_zero); F f = fall(c, p, 1); if (f.d > 48) return float4(0);
      #define COV(x) saturate(0.5 - (x) * k)
      float4 o = float4(0); float ds = fall(c, p - float2(0, 7), 1).d, w = 12.02;
      over(o, float3(0), (c.dark > 0.5 ? 0.75 : 0.30) * 0.5 * (erf1((11.5 - ds) / w) + erf1((11.5 + ds) / w)));
      if (f.d < 13) {
        float3 steel = mix(ramp(bentAt, bent, 12, fract(-0.25 + 292.0 / 360.0 * (f.u - 0.5) + 1)), ramp(flatAt, flat_, 9, (11.5 + c.rail * f.u) / (c.rail + 23)), mm);
        over(o, steel, COV(f.d - 11.5));
        float v = dot(f.n, float2(-0.36, -0.93)), edge = COV(abs(f.d - 10.7) - 0.8); over(o, float3(v > 0 ? 1 : 0), edge * (v > 0 ? 0.12 * smoothstep(0.0, 0.14, v) + 0.83 * v : -0.40 * v));
        if (f.d < 7) { over(o, float3(1), 0.5 * COV(fall(c, p - float2(0.5, 0.8), 1).d - 5.5)); over(o, float3(0), 0.62 * COV(f.d - 5.35)); over(o, steel, COV(f.d - 4.3)); }
        F g = fall(c, p, c.now); float t = min(3.999, g.u * 4); int j = int(t); over(o, mix(warm[j], warm[j + 1], t - j) / 255, COV(g.d - mix(3.6, 4.3, mm)));
      }
      float b = distance(p, onto(c, c.now - 0.5)); over(o, float3(0), 0.55 * c.bead * COV(b - 8)); over(o, float3(1), c.bead * COV(b - 6.6));
      for (int i = int(c.riders) - 1; i >= 0; i--) { float4 r = rider[i]; if (r.z <= 0) continue; float2 q = (p - onto(c, r.x - 0.5)) / (56 * mix(0.7, 1.0, r.z)) + 0.5; if (all(q > 0.004) && all(q < 0.996)) { float4 t = disc.sample(smooth_, float2((q.x + r.y) / 7, q.y)) * r.z; o = float4(t.rgb + o.rgb * (1 - t.a), t.a + o.a * (1 - t.a)); } }
      return o;
    }
    """
}
