// A strip of sea in front of what is already drawn: it mirrors the scene above its line, with foam and the moon on it.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform vec4 u_line;      // height of the line, size of the waves, nearness 0 to 1, time
uniform vec4 u_view;      // middle of the view, zoom, 1 when the scene's picture is upside down
uniform vec2 u_size;      // of the view, in the scene's units
uniform vec4 u_hit[4];    // splashes: x, strength, age, 0
uniform vec4 u_under;     // light under water: x, width, strength, moon x
uniform vec3 u_under_tint;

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

void main()
{
    float x = v_place.x;
    float t = u_line.w;
    // The same waves are in kraken_wave(), which moves the boat.
    float w = sin(x * 0.0105 + t * 0.9 + u_line.x) + 0.55 * sin(x * 0.0230 - t * 1.25 + u_line.x * 2.0) + 0.25 * sin(x * 0.051 + t * 2.1);
    float bump = 0.0;
    float froth = 0.0;
    for (int i = 0; i < 4; i++)
    {
        float d = abs(x - u_hit[i].x);
        float ring = u_hit[i].z * 330.0;
        float k = u_hit[i].y * exp(-u_hit[i].z * 1.5);
        bump += k * 26.0 * exp(-pow((d - ring) / 46.0, 2.0));
        froth += k * exp(-pow((d - ring) / 80.0, 2.0)) + k * 0.8 * exp(-d / 150.0);
    }
    bump *= 0.35 + 0.65 * u_line.z;
    float line = u_line.x + w * u_line.y * 0.5 - bump;
    float deep = v_place.y - line;
    if (deep < -1.0) discard;
    float near = u_line.z;
    // the mirror
    float far = deep / (110.0 + 110.0 * near);
    float r1 = noise(vec2(x * 0.018 / (0.4 + near) + t * 0.35, deep * (0.20 - 0.13 * near) - t * 0.9));
    float r2 = noise(vec2(x * 0.05 / (0.4 + near) - t * 0.5, deep * (0.44 - 0.28 * near) + t * 0.7));
    float slope = (r1 - 0.5) + 0.6 * (r2 - 0.5);
    vec2 from = vec2(x + slope * (16.0 + 90.0 * near) * (0.25 + far), line - deep * (1.15 - 0.25 * near) - 4.0 + slope * 26.0 * near);
    vec2 uv = (from - u_view.xy) * u_view.z / u_size + 0.5;
    uv = clamp(uv, vec2(0.002), vec2(0.998));
    if (u_view.w > 0.5) uv.y = 1.0 - uv.y;
    vec3 mirror = texture2D(gm_BaseTexture, uv).rgb;
    vec3 deepc = mix(vec3(0.03, 0.13, 0.19), vec3(0.01, 0.05, 0.10), clamp(far, 0.0, 1.0));
    float k = mix(0.80, 0.30, clamp(far, 0.0, 1.0));
    vec3 c = mix(deepc, mirror * vec3(0.72, 0.92, 0.96), k);
    // the moon's path
    float path = exp(-pow((x - u_under.w) / (46.0 + 170.0 * near + deep * 0.5), 2.0));
    float spark = smoothstep(0.60, 0.86, r2 * 0.6 + r1 * 0.5);
    c += vec3(0.80, 0.95, 0.95) * path * spark * (0.55 - 0.25 * near);
    c += vec3(0.25, 0.50, 0.55) * smoothstep(0.66, 0.84, r1 * 0.55 + r2 * 0.5) * 0.22;
    // light from below
    float u = exp(-pow((x - u_under.x) / u_under.y, 2.0)) * exp(-pow((deep - 26.0) / 60.0, 2.0)) * u_under.z;
    c += u_under_tint * u * (0.35 + 0.9 * r1);
    // foam on the crest and round the splashes
    float edge = exp(-deep / (2.2 + 4.0 * near));
    float lace = noise(vec2(x * 0.05 + t * 0.4, deep * 0.16 - t * 0.6)) * 0.6 + noise(vec2(x * 0.14 - t * 0.3, deep * 0.4)) * 0.4;
    float foam = edge * smoothstep(0.0, 0.3, near) * (0.28 + 0.5 * smoothstep(0.35, 0.7, lace));
    foam += smoothstep(0.52, 0.78, lace) * exp(-deep / (16.0 + 34.0 * near)) * 0.40 * smoothstep(0.02, 0.35, near);
    foam += clamp(froth, 0.0, 1.0) * smoothstep(0.30, 0.66, lace) * exp(-deep / (40.0 + 60.0 * near)) * 1.1;
    c = mix(c, vec3(0.72, 0.90, 0.93), clamp(foam, 0.0, 0.92));
    gl_FragColor = vec4(c, smoothstep(-1.0, 0.6, deep));
}
