#language slang 2026

import kitty_custom_shader_types;

static const bool GLOW = true;
static const bool LANTERN = true;
static const bool EMBERS = true;

static const float LIGHT_HOLD = 0.15;
static const float LIGHT_RELEASE = 0.25;

static const float GLOW_INTENSITY = 0.65;
static const float GLOW_RADIUS = 0.8;
static const float GLOW_BREATHE_RATE = 1.2;
static const float GLOW_BREATHE_MIN = 0.15;

static const float LANTERN_INTENSITY = 2.0;
static const float LANTERN_RANGE_X = 8.0;
static const float LANTERN_RANGE_Y = 1.6;
static const float LANTERN_FALLOFF = 3.0;
static const float LANTERN_CONTRAST = 0.6;

static const float EMBER_RATE = 14.0;
static const float EMBER_LIFETIME = 0.6;
static const float EMBER_INTENSITY = 0.8;
static const float EMBER_SIZE = 0.15;
static const float EMBER_BIG_CHANCE = 0.15;
static const float EMBER_BIG_SIZE = 1.7;
static const float EMBER_SPARKLE_CHANCE = 0.25;
static const float EMBER_RISE = 1.2;
static const bool EMBERS_FALL = false;
static const float EMBER_DRIFT = 0.5;
static const int EMBER_JUMP_COUNT = 12;
static const float EMBER_INERTIA = 0.3;

static const float TYPING_CELLS = 2.5;
static const float CELL_ASPECT = 0.55;

static const float HALO_REACH = 8.0;
static const float TAU = 6.2831853;
static const float LIGHT_END = LIGHT_HOLD + LIGHT_RELEASE;
static const float SLIDE_JUMP_DURATION = 0.2;
static const float EMBERS_END = max(LIGHT_END, SLIDE_JUMP_DURATION) + EMBER_LIFETIME;

// static const float LONGEST = EMBERS ? EMBERS_END : LIGHT_END;
static const float LONGEST =
    EMBERS_END * float(EMBERS) + LIGHT_END * float(!EMBERS);

// static const float EMBER_DIR = EMBERS_FALL ? 1.0 : -1.0;
static const float EMBER_DIR =
    1.0 * float(EMBERS_FALL) + -1.0 * float(!EMBERS_FALL);

static const int EMBER_SLOTS = int(EMBER_LIFETIME * EMBER_RATE) + 2;
static const float EMBER_REACH = 3.0 * 1.5 * EMBER_SIZE * max(EMBER_BIG_SIZE, 1.1);

static float3
srgb_from_linear(float3 c) {
    c = max(c, float3(0.0));
    return lerp(c * 12.92, 1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), c));
}

static float3
linear_from_srgb(float3 c) {
    c = max(c, float3(0.0));
    return lerp(c / 12.92, pow((c + 0.055) / 1.055, float3(2.4)), step(float3(0.04045), c));
}

static float
luma(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

static float
sd_box(float2 p, float2 h) {
    float2 q = abs(p) - h;
    return length(max(q, float2(0.0))) + min(max(q.x, q.y), 0.0);
}

static float4
cursor_rect(float4 edge, float2 dims) {
    float left = edge.x * dims.x;
    float right = edge.y * dims.x;
    float top = edge.z * dims.y;
    float bottom = edge.w * dims.y;
    return float4(left, dims.y - top, right - left, top - bottom);
}

static float2
cursor_center(float4 c) {
    return c.xy + c.zw * 0.5;
}

static float2
cell_size(float4 c) {
    bool is_bar = c.z < c.w * 0.3;
    bool is_underline = c.w < c.z * 0.6;
    return float2(is_bar ? c.w * CELL_ASPECT : c.z, is_underline ? c.z / CELL_ASPECT : c.w);
}

static float2
cell_top_left(float2 center, float2 half_size, float2 cell) {
    return float2(center.x - half_size.x, center.y + half_size.y - cell.y);
}

static float2
effect_reach(float2 cell) {
    float reach_x = max(max(LANTERN_RANGE_X, GLOW_RADIUS * HALO_REACH),
                        1.3 * EMBER_DRIFT + EMBER_REACH + 0.5);
    float reach_y = max(max(LANTERN_RANGE_Y, GLOW_RADIUS * HALO_REACH * CELL_ASPECT),
                        EMBER_RISE + 0.3);
    return float2(reach_x + 1.0, reach_y + 1.0) * cell;
}

static float3
screen_at(float2 p, float2 dims, KittyTexture bb) {
    float2 uv = float2(p.x, dims.y - p.y) / dims;
    return srgb_from_linear(bb.Sample(uv).rgb);
}

static float
ink_on_text(float3 c, float3 bg) {
    return smoothstep(0.08, 0.4, length(c - bg));
}

static float4
cell_background(float2 p, float2 head_cell, float2 cell, float2 dims, KittyTexture bb) {
    float2 top_left = head_cell + floor((p - head_cell) / cell) * cell;
    float3 left = screen_at(top_left + float2(1.0, 1.0), dims, bb);
    float3 right = screen_at(top_left + float2(cell.x - 1.0, 1.0), dims, bb);
    return float4(left, 1.0 - smoothstep(0.02, 0.08, length(left - right)));
}

static float3
row_background(float2 head_cell, float2 cell, float2 dims, KittyTexture bb, float3 fallback) {
    float4 right = cell_background(head_cell + float2(1.5, 0.5) * cell, head_cell, cell, dims, bb);
    if (right.a > 0.5) return right.rgb;
    float4 left = cell_background(head_cell + float2(-0.5, 0.5) * cell, head_cell, cell, dims, bb);
    return left.a > 0.5 ? left.rgb : fallback;
}

static float4
pixel_background(float2 p, float2 head_cell, float2 cell, float2 dims, KittyTexture bb, float3 fallback) {
    bool in_head = all(floor((p - head_cell) / cell) == float2(0.0));
    if (in_head) return float4(row_background(head_cell, cell, dims, bb, fallback), 1.0);
    return cell_background(p, head_cell, cell, dims, bb);
}

static float
text_ink(float3 c, float4 bg) {
    float contrast = (luma(bg.rgb) < 0.5 ? 1.0 : -1.0) * (luma(c) - luma(bg.rgb));
    return ink_on_text(c, bg.rgb) * bg.a * smoothstep(0.02, 0.1, contrast);
}

static uint
hash(uint x) {
    x ^= x >> 16; x *= 0x7feb352du;
    x ^= x >> 15; x *= 0x846ca68bu;
    x ^= x >> 16;
    return x;
}

static float
random(uint seed, uint n) {
    return float(hash(seed + n * 0x9e3779b9u) & 0xffffu) / 65535.0;
}

static float
ease_out(float x) {
    return 1.0 - (1.0 - x) * (1.0 - x);
}

static float
ease_ice(float x) {
    float y = 1.0 - x;
    return 1.0 - y * y + 4.0 * x * x * x * y * y;
}

static float
glide_at(float t) {
    float p = t / SLIDE_JUMP_DURATION;
    return p >= 1.0 ? 1.0 : ease_ice(p);
}

static float
light_envelope(float t) {
    return 1.0 - smoothstep(LIGHT_HOLD, LIGHT_END, t);
}

static float3
draw_ember(float3 c, float2 p, uint seed, float age, float2 at, float2 pull, float emit,
           float2 cell, float3 color) {


    float ease = ease_out(age);
    float phase = random(seed, 4u);
    float2 origin = at + float2((random(seed, 1u) - 0.5) * cell.x, EMBER_DIR * 0.3 * cell.y);
    float rise = EMBER_RISE * cell.y * lerp(0.5, 1.0, random(seed, 2u)) * ease;
    float sway = EMBER_DRIFT * cell.x * age
               * ((random(seed, 3u) - 0.5) * 2.0 + 0.3 * sin(TAU * (1.5 * age + phase)));
    float2 off = p - (origin + pull * ease + float2(sway, EMBER_DIR * rise));
    float reach = EMBER_REACH * cell.x;
    if (dot(off, off) > reach * reach) return c;



    float scale = random(seed, 5u) < EMBER_BIG_CHANCE ? EMBER_BIG_SIZE
                                                      : lerp(0.8, 1.1, random(seed, 6u));
    float flare = random(seed, 7u) < EMBER_SPARKLE_CHANCE
                ? exp(-pow((age - lerp(0.25, 0.6, random(seed, 8u))) / 0.06, 2.0)) : 0.0;
    float size = EMBER_SIZE * scale * (1.0 + 0.5 * flare) * cell.x * lerp(1.0, 0.4, age);
    float dist2 = dot(off, off) / (size * size);
    if (dist2 > 9.0) return c;
    float life = smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.4, 1.0, age));
    float flicker = 0.8 + 0.2 * sin(40.0 * age + TAU * phase);
    float brightness = lerp(EMBER_INTENSITY * flicker, 1.0, flare);
    return lerp(c, color, clamp(brightness * emit * life * exp(-dist2), 0.0, 1.0));
}

static float3
draw_cursor(float3 c, float2 p, float2 dims, KittyTexture bb, KittyCustomShaderData d,
            float4 edge, float4 prev_edge, float since_change) {
    float4 cur = cursor_rect(edge, dims);
    float2 half_size = cur.zw * 0.5;
    float2 head = cursor_center(cur);
    float2 cell = cell_size(cur);
    float2 head_cell = cell_top_left(head, half_size, cell);


    float3 color = srgb_from_linear(d.cursor_trail_color.a > 0.0
                                    ? d.cursor_trail_color.rgb : d.cursor_color.rgb);
    float3 bg = srgb_from_linear(d.background.rgb);
    float now = d.wrapped_time(3600u);
    float cursor_dist = sd_box(p - head, half_size);
    float fade = light_envelope(since_change);

    float2 prev_center = head;
    if (prev_edge.y > prev_edge.x && prev_edge.z > prev_edge.w)
        prev_center = cursor_center(cursor_rect(prev_edge, dims));





    if (LANTERN && fade > 0.0) {
        float reach = LANTERN_RANGE_X * cell.x;
        float2 scale = float2(1.0, reach / (max(LANTERN_RANGE_Y, 1e-3) * cell.y));
        float dist = sd_box((p - head) * scale, half_size * scale);
        if (dist < reach) {
            float4 bgc = pixel_background(p, head_cell, cell, dims, bb, bg);
            float ink = text_ink(c, bgc);
            if (ink > 0.0) {
                float text_luma = luma(c);
                float target = clamp(text_luma + LANTERN_CONTRAST * (text_luma - luma(bgc.rgb)),
                                     0.0, 1.0);
                float3 lit = clamp(color * (target / max(luma(color), 1e-3)), 0.0, 1.0);
                float light = fade * min(1.0, LANTERN_INTENSITY
                            * pow(1.0 - clamp(dist / reach, 0.0, 1.0), LANTERN_FALLOFF));
                c = lerp(c, lit, light * ink);
            }
        }
    }



    if (GLOW && fade > 0.0 && cursor_dist < GLOW_RADIUS * cell.x * HALO_REACH) {
        float breath = 0.5 - 0.5 * cos(TAU * frac(GLOW_BREATHE_RATE * now));
        float strength = lerp(GLOW_BREATHE_MIN, 1.0, breath);
        float radius = GLOW_RADIUS * cell.x * lerp(0.6, 1.0, breath);


        float outside = max(cursor_dist, 0.0);
        float mask = smoothstep(-1.0, 0.5, cursor_dist);
        float amount = clamp(GLOW_INTENSITY * exp(-outside / radius) * strength * fade, 0.0, 1.0);
        c = lerp(c, color, amount * mask);
    }


    if (EMBERS && since_change < EMBERS_END) {
        float2 delta = head - prev_center;
        bool moved = dot(delta, delta) >= 1.0;
        bool typing = abs(delta.x) <= cell.x * TYPING_CELLS && abs(delta.y) <= cell.y * 0.5;
        bool jump = moved && !typing;

        float2 box = float2((1.3 * EMBER_DRIFT + EMBER_REACH + 0.5) * cell.x, cell.y);
        float2 area_lo = min(prev_center, head) - box;
        float2 area_hi = max(prev_center, head) + box;
        float travel = (EMBER_RISE + 0.3) * cell.y;
        if (EMBER_DIR < 0.0) area_lo.y -= travel; else area_hi.y += travel;
        if (all(p >= area_lo) && all(p <= area_hi)) {



            float newest = floor(now * EMBER_RATE);
            for (int i = 0; i < EMBER_SLOTS; i++) {
                int tick_i = int(newest) - i;
                if (tick_i < 0) break;
                float delta_t = now - float(tick_i) / EMBER_RATE;
                float age = delta_t / EMBER_LIFETIME;
                if (age >= 1.0) break;



                float t_since = since_change - delta_t;
                if (t_since < 0.0) break;
                float emit = light_envelope(t_since);
                if (emit <= 0.0) continue;
                uint seed = hash(uint(tick_i));
                if (random(seed, 0u) > 0.7) continue;
                c = draw_ember(c, p, seed, age, head, float2(0.0), emit, cell, color);
            }




            if (jump && EMBER_JUMP_COUNT > 0) {
                uint jump_seed = hash(uint(max(d.cursor_trail_change_time, 0.0)));
                for (int k = 0; k < EMBER_JUMP_COUNT; k++) {
                    float t = SLIDE_JUMP_DURATION * (float(k) + 0.5) / float(EMBER_JUMP_COUNT);
                    float age = (since_change - t) / EMBER_LIFETIME;
                    if (age < 0.0) break;
                    if (age >= 1.0) continue;
                    float2 at = lerp(prev_center, head, glide_at(t));
                    c = draw_ember(c, p, hash(jump_seed + uint(k)), age, at,
                                   (head - at) * EMBER_INERTIA, 1.0, cell, color);
                }
            }
        }
    }

    return c;
}

public float4
fragment_main(float4 color, KittyTextures t, KittyCustomShaderData d) {
    float2 dims = max(float2(d.viewport_size_pixels) * t.viewport.zw, float2(1.0));




    float4 edge = d.cursor_trail_edge;
    float4 prev_edge = d.cursor_trail_prev_edge;
    float age = d.cursor_trail_age;
    if (d.cursor_trail_color.a <= 0.0) {
        float hist_age = d.cursor_trail_history_age[0].x;
        if (hist_age < 0.0 || hist_age >= LONGEST) return color;
        edge = d.cursor_trail_history_to[0];


        prev_edge = d.cursor_trail_history_from[0];
        age = hist_age;
    }
    if (age < 0.0 || age >= LONGEST) return color;
    if (edge.y <= edge.x || edge.z <= edge.w) return color;



    float2 p = float2(t.pos.x, 1.0 - t.pos.y) * dims;


    float4 cur = cursor_rect(edge, dims);
    float2 cell = cell_size(cur);
    float2 head = cursor_center(cur);
    float2 prev_center = head;
    if (prev_edge.y > prev_edge.x && prev_edge.z > prev_edge.w)
        prev_center = cursor_center(cursor_rect(prev_edge, dims));
    float2 reach = effect_reach(cell);
    if (any(p < min(head, prev_center) - reach) || any(p > max(head, prev_center) + reach))
        return color;

    float3 before = srgb_from_linear(color.rgb);
    float3 after = draw_cursor(before, p, dims, t.backbuffer, d, edge, prev_edge, age);
    if (any(after != before)) color.rgb = linear_from_srgb(after);
    return color;
}
