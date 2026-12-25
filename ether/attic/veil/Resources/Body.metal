// The figure: half a million grains of dust, folded by a strange attractor.
//
//   dust      moves every grain one step along the attractor and drops its light on the page
//   settle    blends that light into the picture so far, which is what turns grain into silk
//   body_*    develops the picture: colour, halo, background
//
// Depth is time. Every slice of the figure is a moment of the sound, from its beginning at the
// back to its end at the front. While a sound forms, grains leave a cloud of noise for their
// place in the figure, at the pace the model removes noise from the sound.

#include <metal_stdlib>
using namespace metal;

/// Must match `Uniforms` in Painter.swift.
struct Uniforms {
    float4 shape;       // the attractor's four numbers, halfway through the sound
    float4 sweep;       // how far they travel from its beginning to its end
    float4 bend;        // how the line it hangs on curves: two phases, two widths
    float4 turn;        // cos and sin of yaw, cos and sin of pitch
    float4 bands;       // low, mid and high loudness right now
    float2 size;        // pixels
    float2 centre;      // pixels
    float2 pointer;     // figure units (1 = radius), y up
    float2 edge;        // the veil's radii, figure units
    float radius;       // pixels
    float time;
    float noise;        // 1 = only noise, 0 = formed
    float depth;        // longer sounds reach deeper
    float grain;        // fewer steps leave it softer
    float touch;        // the pointer is moving through it
    float hover;
    float playhead;     // 0 to 1
    float focus;        // depth that is sharp
    float playing;
    float held;         // a word is being dragged, so show the veil's edge
    float forming;
    float keep;         // share of the previous picture that stays
    float linger;       // the same for its afterimage
    float exposure;
    uint frame;
    uint count;
    uint words;
};

// MARK: Chance

static uint scramble(uint x) {
    uint s = x * 747796405u + 2891336453u;
    uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}

struct Chance {
    uint state;
    float next() thread { state = scramble(state); return float(state >> 8) * 0x1p-24f; }
    float2 disc() thread { float r = sqrt(next()), a = next() * 2 * M_PI_F; return r * float2(cos(a), sin(a)); }
    float2 normal() thread {
        float r = sqrt(-2 * log(max(next(), 1e-6f))), a = next() * 2 * M_PI_F;
        return r * float2(cos(a), sin(a));
    }
};

// MARK: Dust

static float3 turned(float3 p, float4 t) {
    p = float3(t.x * p.x + t.y * p.z, p.y, t.x * p.z - t.y * p.x);
    return float3(p.x, t.z * p.y - t.w * p.z, t.w * p.y + t.z * p.z);
}

/// The line the slices hang on. Must match `Figure.spine`.
static float3 spine(float s, float depth, float4 bend) {
    float a = (s - 0.5) * 2;
    return depth * float3(bend.z * sin(a * 1.9 + bend.x), bend.w * sin(a * 2.7 + bend.y), a);
}

static float loudness(constant float *field, float s) {
    float x = saturate(s) * 63;
    int i = min(int(x), 62);
    return mix(field[i], field[i + 1], x - i);
}

kernel void dust(device float2 *grains [[buffer(0)]],
                 device atomic_uint *light [[buffer(1)]],
                 constant Uniforms &u [[buffer(2)]],
                 constant float *field [[buffer(3)]],
                 constant float4 *words [[buffer(4)]],     // place, then direction from the centre
                 constant float4 *pulls [[buffer(5)]],     // stream, pull, half width, half height
                 uint i [[thread_position_in_grid]])
{
    Chance own = { scramble(i * 2u + 1u) };                    // this grain's own, every frame
    Chance now = { scramble(i ^ scramble(u.frame + 77u)) };    // new every frame
    float s = (float(i) + 0.5) / float(u.count);
    uint role = i & 63u;
    float3 p;
    float cool = 0.25, energy = 1, blur = 0, blush = 0;

    if (role == 0) {
        // The veil's edge.
        float a = own.next() * 2 * M_PI_F + u.time * 0.006;
        float r = 1 + 0.006 * own.normal().x;
        p = float3(u.edge.x * cos(a) * r, u.edge.y * sin(a) * r, 0);
        energy = 0.30 + 1.6 * u.held;
        cool = 0.45;
    } else if (role <= 3 && u.words > 0) {
        // Streams running from every word that can be heard into the figure.
        uint k = (i >> 6) % u.words;
        float4 word = words[k];
        float stream = pulls[k].x;
        if (stream <= 0) return;
        float t = fract(own.next() + u.time * (0.035 + 0.22 * u.forming));      // 0 at the word
        float2 start = word.xy * 0.90, bend = float2(-word.y, word.x) * 0.20;
        float2 at = mix(mix(start, start * 0.5 + bend, t), mix(start * 0.5 + bend, float2(0), t), t);
        at += own.normal() * (0.010 + 0.055 * t * t);
        p = float3(at, 0);
        energy = stream * (0.50 + 0.9 * u.forming) * smoothstep(0.0, 0.25, t) * (1 - 0.6 * t);
        cool = 0.30;
    } else {
        float2 g = u.frame == 0 ? own.disc() * 1.5 : grains[i];
        float a = (s - 0.5) * 2;
        float4 q = u.shape + u.sweep * a * (0.35 + 0.65 * u.depth);
        q.xy += 0.11 * u.bands.y * sin(a * 7 - u.time * 3.1 + float2(0, 1.7));     // mids run through the folds
        g = float2(sin(q.x * g.y) + q.z * cos(q.x * g.x), sin(q.y * g.x) + q.w * cos(q.y * g.y));
        g += 0.006 * (float2(now.next(), now.next()) - 0.5);
        grains[i] = g;

        float2 flat = g / (1 + abs(q.zw));
        float loud = loudness(field, s);
        float ends = smoothstep(0.0, 0.16, s) * smoothstep(1.0, 0.86, s);           // out of nothing and back
        float swell = (0.60 + 0.44 * loud + 0.16 * u.bands.x) * (0.45 + 0.55 * ends);  // lows open it
        // Short sounds are one broad leaf, long ones a ribbon.
        p = turned(float3(flat * swell, 0) + spine(s, u.depth, u.bend), u.turn) * (1.12 / (0.58 + 0.56 * u.depth));

        // The moment being heard is in focus, and it blushes. The rest falls away from it.
        float since = (s - u.playhead) / 0.007;
        blush = exp(-since * since) * u.playing * (0.5 + u.bands.x + u.bands.y);
        blur = max(abs(p.z - u.focus) - 0.10, 0.0f) * 0.036 + u.grain;
        energy = (0.90 + 0.30 * p.z) * ends;
        cool = 0.5 + 0.5 * sin(flat.x * 2.1 - flat.y * 1.6 + a * 2.6 + u.bend.x * 2);

        // Highs shake some of it loose.
        float loose = own.next();
        if (loose < 0.10) p.xy += own.disc() * u.bands.z * 0.30;

        // Out of the noise. Every grain has its own moment to give in.
        float lost = smoothstep(-0.18, 0.18, u.noise * 1.36 - 0.18 - own.next());
        if (lost > 0) {
            float2 n = own.normal(), m = own.normal();
            float w = u.time * (0.10 + 0.25 * own.next());
            float3 adrift = float3(cos(w) * n.x - sin(w) * n.y, 0.8 * (sin(w) * n.x + cos(w) * n.y), m.x) * 0.72;
            p = mix(p, adrift, lost);
            energy = mix(energy, 0.75, lost);
            cool = mix(cool, 0.55, lost);
            blur *= 1 - lost;
        }

        // Near words draw it out, banished ones make it shrink away.
        float r = length(p.xy);
        float2 way = p.xy / max(r, 1e-4f);
        float drawn = 0;
        for (uint k = 0; k < u.words; k++) {
            float along = max(dot(way, words[k].zw), 0.0f);
            along *= along; along *= along; along *= along;
            drawn += pulls[k].y * along;
        }
        p.xy *= max(1 + drawn * min(r, 1.3f), 0.35f);

        // It parts around the pointer, as smoke would.
        float2 off = p.xy - u.pointer;
        float close = exp(-dot(off, off) / 0.045) * u.touch;
        p.xy += (off * 0.9 + float2(-off.y, off.x) * 0.8) * close;

        p.xy *= 3.4 / (3.4 - p.z);

        // It dims behind the words, so that they can be read.
        for (uint k = 0; k < u.words; k++) {
            float2 over = (p.xy - words[k].xy) / pulls[k].zw;
            energy *= mix(0.22, 1.0, smoothstep(0.3, 2.4, dot(over, over)));
        }
    }

    float2 at = u.centre + float2(p.x, -p.y) * u.radius + now.disc() * (blur * u.radius + 0.7);
    if (any(at < 0) || any(at >= u.size)) return;
    uint2 pixel = uint2(at);
    uint k = (pixel.y * uint(u.size.x) + pixel.x) * 3;
    atomic_fetch_add_explicit(&light[k], uint(energy * (1 - cool) * 64), memory_order_relaxed);
    atomic_fetch_add_explicit(&light[k + 1], uint(energy * cool * 64), memory_order_relaxed);
    if (blush > 0.02) atomic_fetch_add_explicit(&light[k + 2], uint(blush * 1500), memory_order_relaxed);
}

/// r: warm light, g: cool light, b: an afterimage that takes seconds to fade, a: the blush.
kernel void settle(device packed_uint3 *light [[buffer(0)]],
                   constant Uniforms &u [[buffer(1)]],
                   texture2d<float, access::read_write> page [[texture(0)]],
                   uint2 at [[thread_position_in_grid]])
{
    uint k = at.y * uint(u.size.x) + at.x;
    float3 fresh = float3(uint3(light[k])) * u.exposure;
    light[k] = packed_uint3(0);
    if (u.keep <= 0) { page.write(float4(fresh.xy, fresh.x + fresh.y, fresh.z), at); return; }
    float4 old = page.read(at);
    float3 picture = mix(fresh, old.rga, u.keep);
    float ghost = mix(picture.x + picture.y, old.b, u.linger);
    page.write(float4(picture.xy, ghost, picture.z), at);
}

// MARK: Developing

vertex float4 body_vertex(uint i [[vertex_id]]) {
    return float4(float2((i << 1) & 2, i & 2) * 2 - 1, 0, 1);
}

/// A wide, smooth read of a coarse mip level (cubic, in four taps).
static float4 soft(texture2d<float> page, float2 uv, float lod) {
    constexpr sampler smooth(filter::linear, mip_filter::nearest, address::clamp_to_edge);
    float2 size = float2(page.get_width(uint(lod)), page.get_height(uint(lod)));
    float2 x = uv * size - 0.5, f = fract(x);
    x -= f;
    float2 f2 = f * f, f3 = f2 * f, w0 = (1 - 3 * f + 3 * f2 - f3) / 6, w1 = (4 - 6 * f2 + 3 * f3) / 6, w3 = f3 / 6;
    float2 w2 = 1 - w0 - w1 - w3, g0 = w0 + w1, g1 = w2 + w3;
    float2 a = (x - 0.5 + w1 / g0) / size, b = (x + 1.5 + w3 / g1) / size;
    return g0.y * (g0.x * page.sample(smooth, a, level(lod)) + g1.x * page.sample(smooth, float2(b.x, a.y), level(lod)))
         + g1.y * (g0.x * page.sample(smooth, float2(a.x, b.y), level(lod)) + g1.x * page.sample(smooth, b, level(lod)));
}

/// Skin in the dark: cool half-tones where the dust is thin, flesh, then pearl where it folds.
static float3 flesh(float t) {
    const float3 smoke = float3(0.155, 0.165, 0.190), mauve = float3(0.450, 0.255, 0.300);
    const float3 rose = float3(0.835, 0.560, 0.520), pearl = float3(0.985, 0.895, 0.830);
    float3 c = mix(smoke, mauve, smoothstep(0.05, 0.30, t));
    c = mix(c, rose, smoothstep(0.24, 0.58, t));
    return mix(c, pearl, smoothstep(0.52, 0.95, t));
}

fragment float4 body_fragment(float4 at [[position]],
                              constant Uniforms &u [[buffer(0)]],
                              texture2d<float> page [[texture(0)]])
{
    constexpr sampler smooth(filter::linear, mip_filter::nearest, address::clamp_to_edge);
    float2 uv = at.xy / u.size;
    float4 here = page.read(uint2(at.xy));
    float4 close = soft(page, uv, 3), wide = soft(page, uv, 5);

    float sum = here.r + here.g;
    float tone = log2(1 + 6.5 * sum) * 0.33;
    tone *= 0.42 + 0.58 * smoothstep(0.0, 0.75, tone);          // keep the haze down and the folds up
    tone = tone < 0.6 ? tone : 0.6 + 0.42 * (1 - exp(-(tone - 0.6) / 0.62));    // and never burn out
    float nacre = smoothstep(0.50, 0.90, here.g / max(sum, 1e-4f));
    float3 silk = flesh(tone);
    silk = mix(silk, float3(0.62, 0.72, 0.74) * dot(silk, float3(0.40, 0.45, 0.15)) * 1.5, 0.50 * nacre * (1 - 0.6 * saturate(tone)));
    silk *= 1 - exp(-3.6 * tone);

    // Satin: read the light as a relief, and let one lamp graze it from the upper left.
    float2 d = 3.0 / u.size;
    float4 east = page.sample(smooth, uv + float2(d.x, 0), level(1)), west = page.sample(smooth, uv - float2(d.x, 0), level(1));
    float4 north = page.sample(smooth, uv - float2(0, d.y), level(1)), south = page.sample(smooth, uv + float2(0, d.y), level(1));
    float2 slope = float2(log2((1 + 5 * (east.r + east.g)) / (1 + 5 * (west.r + west.g))),
                          log2((1 + 5 * (north.r + north.g)) / (1 + 5 * (south.r + south.g))));
    float graze = saturate(dot(normalize(float3(-slope * (0.9 + 0.8 * tone * tone), 1)), normalize(float3(-0.55, 0.62, 0.56))));
    silk *= mix(0.66, 0.46, saturate(tone)) + mix(0.66, 0.80, saturate(tone)) * graze;
    silk += float3(1.0, 0.94, 0.89) * pow(graze, 18) * 0.30 * smoothstep(0.15, 0.6, tone);

    // The room: aubergine, warmed by whatever is burning in the middle of it.
    float far = length((at.xy - u.centre) / u.radius);
    float3 room = mix(float3(0.112, 0.040, 0.070), float3(0.058, 0.020, 0.040), smoothstep(0.1, 3.0, far));
    float lamp = 1 - exp(-0.8 * (wide.r + wide.g)), near = 1 - exp(-0.6 * (close.r + close.g));
    room += float3(0.120, 0.040, 0.066) * lamp + float3(0.120, 0.050, 0.056) * near * (1 + u.hover + u.bands.x);
    room += float3(0.030, 0.060, 0.070) * (1 - exp(-1.2 * max(here.b - sum, 0.0f)));

    float3 colour = room * (1 - 0.7 * saturate(tone)) + silk;
    // The moment being heard, a cross-section burning through the cloth.
    float flush = 1 - exp(-0.55 * here.a);
    colour = mix(colour, mix(float3(0.900, 0.250, 0.300), float3(1.0, 0.72, 0.62), smoothstep(0.35, 0.95, flush)), flush);
    colour += float3(0.70, 0.15, 0.19) * (1 - exp(-0.9 * close.a)) * 0.40;
    colour = 1 - exp(-1.45 * colour * (1 + 0.45 * colour));
    Chance speck = { scramble(uint(at.x) + scramble(uint(at.y) + u.frame * 3u)) };
    colour += (speck.next() + speck.next() - 1) * (1.0 / 255 + 0.010 * colour);
    return float4(colour, 1);
}
