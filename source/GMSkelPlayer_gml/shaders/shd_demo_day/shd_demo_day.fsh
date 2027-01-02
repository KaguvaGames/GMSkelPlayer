// A sky with the sun low, lit clouds, and four rows of land that move slower the farther they are: table mountains or round hills.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform float u_time;
uniform vec4 u_cam;       // middle of the view, style (0 table mountains, 1 hills), height of the horizon
uniform vec4 u_sun;       // x and y from the middle of the view, radius, strength
uniform vec3 u_pal[7];    // top of the sky, middle, horizon, sunlight, far land, near land, shadow of the clouds

float hash(vec2 p)
{
    vec2 q = fract(p * vec2(0.1031, 0.1030));
    q += dot(q, q.yx + 33.33);
    return fract((q.x + q.y) * q.x);
}

float noise(vec2 p)
{
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x);
    float b = mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x);
    return mix(a, b, f.y);
}

float cloud(vec2 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++)
    {
        v += a * noise(p);
        p = p * 2.03 + vec2(17.0, 9.0);
        a *= 0.5;
    }
    return v;
}

float ridge(float x, float k, float style)
{
    float h;
    if (style < 0.5)
    {
        float n = noise(vec2(x * 0.0042, k * 7.3)) * 0.72 + noise(vec2(x * 0.013, k * 3.1)) * 0.28;
        h = smoothstep(0.44, 0.50, n) * 0.50 + smoothstep(0.58, 0.63, n) * 0.38 + n * 0.28;
        h += (noise(vec2(x * 0.06, k)) - 0.5) * 0.05;
    }
    else
    {
        h = 0.45 + 0.30 * sin(x * 0.0042 + k * 2.1) + 0.18 * sin(x * 0.0093 + k * 4.7);
    }
    return h;
}

// Round trees on the hills, in groups: how far they stand over the ground.
float trees(float x, float k)
{
    float h = 0.0;
    float size = 15.0 + 5.0 * k;
    for (int i = -1; i <= 1; i++)
    {
        float cell = floor(x / size) + float(i);
        float a = hash(vec2(cell, k * 3.7));
        float group = noise(vec2(cell * 0.11, k * 5.0));
        float wide = size * (0.55 + 0.55 * a) * smoothstep(0.50, 0.62, group);
        float d = (x - (cell + 0.5 + (a - 0.5) * 0.5) * size) / max(wide, 0.01);
        h = max(h, wide * 1.5 * sqrt(max(0.0, 1.0 - d * d)));
    }
    return h;
}

void main()
{
    vec2 p = v_place - u_cam.xy;
    float h = clamp((u_cam.w - p.y) / 560.0, 0.0, 1.0);
    vec3 c = mix(u_pal[2], u_pal[1], smoothstep(0.0, 0.42, h));
    c = mix(c, u_pal[0], smoothstep(0.30, 1.0, h));
    vec2 s = p - u_sun.xy;
    float d = length(s);
    c += u_pal[3] * (0.60 * exp(-max(0.0, d - u_sun.z) / 70.0) + 0.34 * exp(-d / 360.0)) * u_sun.w;
    c = mix(c, vec3(1.0, 0.96, 0.84) * 1.15, smoothstep(u_sun.z + 1.5, u_sun.z - 1.5, d) * min(1.0, u_sun.w));
#ifdef GL_ES
    float from = -1.0;
    // phones: what a row of land hides is not worked out. The picture is the same
    for (int i = 0; i < 4; i++)
    {
        float k = float(i) / 3.0;
        float x = p.x + u_cam.x * (0.06 + 0.09 * float(i) + 0.05 * k * k) + 900.0 * float(i);
        float top = u_cam.w + 14.0 + 46.0 * k * k + 10.0 * k - mix(190.0, 120.0, k) * (u_cam.z < 0.5 ? 1.0 : 0.72) * ridge(x, float(i) + 1.0, u_cam.z);
        if (p.y > top + 1.0) from = float(i);
    }
    if (from < 0.0)
#endif
    for (int i = 0; i < 2; i++)
    {
        float k = float(i);
        vec2 q = (p + u_cam.xy * (0.03 + 0.03 * k)) * vec2(0.0030 + 0.0014 * k, 0.0088 + 0.003 * k) + vec2(u_time * (0.010 + 0.010 * k), 3.0 + 7.0 * k);
        float v = cloud(q);
        vec2 to = normalize(-s + vec2(0.001)) * vec2(0.055, 0.10);
        float v2 = cloud(q + to);
        float cover = 0.50 + 0.07 * u_cam.z + 0.03 * k + 0.16 * smoothstep(0.55, 1.0, h);
        float a = smoothstep(cover, cover + 0.13, v);
        float lit = clamp(0.5 + (v - v2) * 5.0, 0.0, 1.0);
        vec3 body = mix(u_pal[6], mix(u_pal[3], vec3(1.0), 0.45), lit);
        body = mix(body, u_pal[2], 0.35 * smoothstep(0.35, 0.0, h));
        float rim = smoothstep(cover, cover + 0.04, v) * (1.0 - smoothstep(cover + 0.04, cover + 0.15, v));
        c = mix(c, body, a * (0.86 - 0.22 * k));
        c += u_pal[3] * rim * 0.55 * exp(-d / 260.0) * u_sun.w;
    }
    for (int i = 0; i < 4; i++)
    {
#ifdef GL_ES
        if (float(i) < from) continue;
#endif
        float k = float(i) / 3.0;
        float slow = 0.06 + 0.09 * float(i) + 0.05 * k * k;
        float x = p.x + u_cam.x * slow + 900.0 * float(i);
        float tall = mix(190.0, 120.0, k) * (u_cam.z < 0.5 ? 1.0 : 0.72);
        float foot = u_cam.w + 14.0 + 46.0 * k * k + 10.0 * k;
        float top = foot - tall * ridge(x, float(i) + 1.0, u_cam.z);
        float in_land = smoothstep(top - 0.9, top + 0.9, p.y);
#ifdef GL_ES
        if (p.y < top - (u_cam.z > 0.5 ? 60.0 : 1.0)) continue; // no tree is taller
#endif
        float right = foot - tall * ridge(x + 5.0, float(i) + 1.0, u_cam.z);
        float slope = clamp((top - right) / 5.0 * -sign(u_sun.x - p.x + 0.001), -1.0, 1.0);
        vec3 land = mix(u_pal[4], u_pal[5], k);
        float deep = (p.y - top) / tall;
        float wave = cloud(vec2(x * 0.011, p.y * 0.016) + k * 5.0);
        if (u_cam.z < 0.5)
        {
            float layer = (p.y - foot) * 0.060 + wave * 2.6 + k * 9.0;
            float hard = smoothstep(0.30, 0.52, noise(vec2(layer, k * 3.0)));
            float crack = smoothstep(0.52, 0.70, cloud(vec2(x * 0.030 + wave * 1.4, p.y * 0.006 + k * 7.0)));
            land *= 0.84 + 0.20 * hard + 0.10 * wave - 0.13 * crack * smoothstep(0.02, 0.2, deep);
        }
        else land *= 0.82 + 0.36 * wave;
        land = mix(land, u_pal[2], (0.62 - 0.50 * k) * (0.55 + 0.45 * smoothstep(0.1, 1.0, deep)));
        land += u_pal[3] * (0.40 * exp(-max(0.0, p.y - top) / (3.5 + 4.0 * k)) * (0.35 + 0.65 * exp(-abs(s.x) / 420.0)) + 0.16 * max(0.0, slope) * exp(-deep * 2.0)) * u_sun.w;
        land = mix(land, u_pal[2] * 1.02, 0.42 * smoothstep(0.55, 1.15, deep) * (1.0 - 0.5 * k));
        if (u_cam.z > 0.5)
        {
            float wood = trees(x, float(i) + 1.0);
            float leaf = 0.5 + 0.5 * clamp((top - p.y) / max(wood, 1.0), 0.0, 1.0) + 0.3 * (cloud(vec2(x, p.y) * 0.09) - 0.5);
            vec3 green = mix(mix(u_pal[4], u_pal[5], k) * vec3(0.50, 0.66, 0.62) * (0.60 + 0.75 * leaf), u_pal[2], 0.50 - 0.44 * k);
            c = mix(c, green, smoothstep(top - wood - 0.9, top - wood + 0.9, p.y) * step(0.5, wood));
        }
        c = mix(c, land, in_land);
    }
    gl_FragColor = vec4(c, 1.0);
}
