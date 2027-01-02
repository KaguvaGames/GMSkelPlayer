// A beach seen from above the water line: ripples that lie in depth, a wet strip by the sea, and the low sun on it.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform vec4 u_beach;     // line of the water, bottom, time, x of the sun
uniform vec3 u_tint[3];   // dry sand, wet sand, sunlight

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
    float z = clamp((p.y - u_beach.x) / (u_beach.y - u_beach.x), 0.0, 1.0);
    float size = 0.30 + 0.85 * z;                                  // the size of things at this depth
    float shore = u_beach.x + 7.0 * sin(p.x * 0.006 + u_beach.z * 0.5) + 5.0 * sin(p.x * 0.017 - u_beach.z * 0.7) + 9.0 * sin(u_beach.z * 0.8);
    float deep = p.y - shore;
    if (deep < -1.0) discard;
    vec2 q = vec2((p.x - 640.0) / size + 640.0, log(size) * 900.0);
    float wind = sin(q.y * 0.16 + 3.0 * noise(q * 0.011) * 3.0 + q.x * 0.012);
    float bump = noise(q * 0.022) * 0.55 + noise(q * 0.10) * 0.45;
    vec3 c = u_tint[0] * (0.60 + 0.42 * bump);
    c += u_tint[2] * 0.16 * smoothstep(0.15, 0.95, wind) * (0.5 + 0.5 * bump);
    c *= 1.0 - 0.16 * smoothstep(-0.2, -0.95, wind);
    float mark = noise(q * vec2(0.046, 0.085) + 20.0);
    c *= 1.0 - 0.28 * smoothstep(0.66, 0.80, mark) + 0.10 * smoothstep(0.60, 0.66, mark);
    float wet = exp(-max(0.0, deep) / 24.0);
    c = mix(c, u_tint[1] * (0.85 + 0.3 * bump), wet * 0.9);
    c += u_tint[2] * wet * 0.9 * exp(-pow((p.x - u_beach.w) / 260.0, 2.0)) * (0.35 + 0.65 * noise(vec2(p.x * 0.05, p.y * 0.35 - u_beach.z)));
    float grain = hash(floor(q * 1.3));
    c += u_tint[2] * step(0.988, grain) * 0.35;
    float foam = exp(-pow((deep - 2.5) / 3.2, 2.0)) * (0.55 + 0.45 * noise(vec2(p.x * 0.07, u_beach.z * 0.8)));
    c = mix(c, vec3(1.0, 0.93, 0.88), foam * 0.85);
    c *= 1.0 - 0.34 * z * z;
    gl_FragColor = vec4(c, smoothstep(-1.0, 1.0, deep));
}
