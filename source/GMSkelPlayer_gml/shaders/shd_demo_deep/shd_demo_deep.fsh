// Deep water: light falls in from above in moving rays, and glowing reefs stand at the bottom.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform float u_time;
uniform vec4 u_cam;       // middle of the view
uniform vec4 u_orb;       // a light in the water: x, y, reach, strength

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
    float h = clamp((p.y + 420.0) / 1500.0, 0.0, 1.0);
    vec3 c = mix(vec3(0.07, 0.40, 0.56), vec3(0.02, 0.13, 0.30), smoothstep(0.0, 0.45, h));
    c = mix(c, vec3(0.012, 0.035, 0.12), smoothstep(0.35, 0.95, h));
    c += vec3(0.10, 0.03, 0.20) * exp(-pow((p.x - 1150.0) / 620.0, 2.0)) * smoothstep(0.25, 0.7, h);
    vec2 q = p - vec2(300.0, -900.0);
    float a = atan(q.x, q.y);
    float ray = noise(vec2(a * 17.0 + u_time * 0.10, u_time * 0.16)) * 0.6 + noise(vec2(a * 41.0 - u_time * 0.14, 4.0)) * 0.4;
    c += vec3(0.24, 0.62, 0.70) * smoothstep(0.45, 0.95, ray) * 0.62 * exp(-length(q) / 720.0) * 2.0;
    float fog = cloud(p * vec2(0.0022, 0.0034) + vec2(u_time * 0.02, -u_time * 0.012));
    c *= 0.72 + 0.56 * fog;
    for (int i = 0; i < 3; i++)
    {
        float k = float(i);
        float x = p.x - u_cam.x * (0.72 - 0.26 * k) + 700.0 * k;
        float top = 800.0 - u_cam.y * 0.1 + 32.0 * k - 190.0 * pow(noise(vec2(x * 0.0042, k * 8.0 + 2.0)), 1.6) - 62.0 * noise(vec2(x * 0.017, k)) - 30.0 * abs(sin(x * 0.043 + 2.0 * sin(x * 0.011))) * noise(vec2(x * 0.02, 5.0));
        float in_reef = smoothstep(top - 1.5, top + 1.5, p.y);
        vec3 reef = mix(vec3(0.030, 0.12, 0.25), vec3(0.008, 0.022, 0.065), k * 0.5);
        reef += vec3(0.10, 0.36, 0.46) * (1.0 - 0.38 * k) * 0.34 * exp(-max(0.0, p.y - top) / 9.0);
        vec2 cell = floor(vec2(x, p.y) / 27.0);
        vec2 at = fract(vec2(x, p.y) / 27.0) - 0.5 - (vec2(hash(cell + k), hash(cell + 3.0 + k)) - 0.5) * 0.7;
        float glow = step(0.80, hash(cell + 7.0 + k)) * (0.55 + 0.45 * sin(u_time * 1.4 + hash(cell) * 30.0));
        vec3 tint = mix(vec3(0.15, 0.95, 0.85), vec3(1.0, 0.35, 0.75), step(0.55, hash(cell + 11.0)));
        reef += tint * glow * (smoothstep(0.12, 0.05, length(at)) + 0.22 * exp(-dot(at, at) * 26.0)) * exp(-max(0.0, p.y - top) / 150.0);
        c = mix(c, reef, in_reef);
    }
    float d = length(p - u_orb.xy);
    c += vec3(1.0, 0.72, 0.36) * u_orb.w * (0.22 * exp(-d / u_orb.z) + 0.06 * exp(-d / (u_orb.z * 3.0)));
    gl_FragColor = vec4(c, 1.0);
}
