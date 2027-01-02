// Night: a moon, stars, clouds with a bright edge, and rocks at the horizon.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform float u_time;
uniform vec4 u_moon;      // x, y, radius, storm 0 to 1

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

void main()
{
    vec2 p = v_place;
    float h = clamp((430.0 - p.y) / 520.0, 0.0, 1.0);
    vec3 c = mix(vec3(0.20, 0.46, 0.56), vec3(0.05, 0.10, 0.24), pow(h, 0.55));
    c = mix(c, vec3(0.03, 0.04, 0.13), h * h);
    // stars
    vec2 cell = floor(p / 13.0);
    vec2 at = fract(p / 13.0) - vec2(0.5) - (vec2(hash(cell + 3.1), hash(cell + 8.7)) - 0.5) * 0.7;
    float lit = step(0.90, hash(cell)) * smoothstep(0.13, 0.02, length(at)) * h;
    c += vec3(0.8, 0.9, 1.0) * lit * (0.5 + 0.5 * sin(u_time * 2.0 + hash(cell + 5.0) * 40.0));
    // the moon
    vec2 m = p - u_moon.xy;
    float d = length(m);
    float disc = smoothstep(u_moon.z + 1.2, u_moon.z - 1.2, d);
    float marks = 0.80 + 0.32 * cloud(m / 26.0 + vec2(4.0, 2.0));
    vec3 moon = vec3(1.0, 0.97, 0.86) * marks * (1.0 - 0.18 * pow(d / u_moon.z, 4.0));
    c = mix(c, moon, disc);
    c += vec3(0.62, 0.80, 0.86) * (0.55 * exp(-max(0.0, d - u_moon.z) / 55.0) + 0.15 * exp(-d / 330.0)) * (1.0 - disc);
    // clouds: two layers; near the moon their edges shine
    for (int i = 0; i < 2; i++)
    {
        float k = float(i);
        vec2 q = p * vec2(0.0036 + 0.0016 * k, 0.0085 + 0.003 * k) + vec2(u_time * (0.012 + 0.014 * k), 3.0 + 7.0 * k);
        float v = cloud(q);
        float cover = 0.55 + 0.17 * exp(-d / 95.0) - 0.09 * u_moon.w - 0.03 * k + 0.10 * smoothstep(330.0, 430.0, p.y);
        float a = smoothstep(cover, cover + 0.17, v);
        float rim = smoothstep(cover, cover + 0.05, v) * (1.0 - smoothstep(cover + 0.04, cover + 0.20, v));
        vec3 body = mix(vec3(0.05, 0.09, 0.19), vec3(0.17, 0.30, 0.42), smoothstep(cover + 0.32, cover, v)) * (0.75 + 0.35 * exp(-d / 240.0));
        c = mix(c, body, a * 0.90);
        c += vec3(0.75, 0.88, 0.90) * rim * (0.10 + 0.42 * exp(-d / 150.0));
    }
    // rocks far away, in the haze
    float land = 0.0;
    float s1 = 436.0 - 105.0 * pow(max(0.0, 1.0 - abs(p.x - 1130.0) / 150.0), 1.6) - 26.0 * noise(vec2(p.x / 26.0, 1.0)) * smoothstep(960.0, 1060.0, p.x);
    float s2 = 436.0 - 62.0 * pow(max(0.0, 1.0 - abs(p.x - 60.0) / 190.0), 1.3) - 16.0 * noise(vec2(p.x / 19.0, 5.0)) * smoothstep(260.0, 170.0, p.x);
    land = max(smoothstep(s1 - 1.0, s1 + 1.0, p.y) * step(980.0, p.x), smoothstep(s2 - 1.0, s2 + 1.0, p.y) * step(p.x, 250.0));
    c = mix(c, vec3(0.10, 0.22, 0.32), land * 0.9);
    c += vec3(0.20, 0.38, 0.42) * exp(-abs(p.y - 432.0) / 34.0) * 0.55;
    gl_FragColor = vec4(c, 1.0);
}
