// The ground the characters stand on. The shape is the sum in LandStage.ground(), so that feet and picture agree.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform vec4 u_line;      // height, size of the hills, grass 0 to 1, time
uniform vec4 u_rocks[12]; // x, half width, height, a number
uniform vec4 u_dark[10];  // shadows of feet: x, y, reach, strength
uniform vec4 u_light;     // direction of the light, how dark the whole is (1: a near shape in the dark), shift of x
uniform vec3 u_soil[4];   // top, body, deep, light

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

float base(float x)
{
    return u_line.x - (40.0 * sin(x * 0.0031) + 24.0 * sin(x * 0.0083 + 1.0) + 9.0 * sin(x * 0.021 + 2.0)) * u_line.y;
}

void main()
{
    float x = v_place.x + u_light.w;
    float y = v_place.y;
    float ground = base(x);
    float slope = (base(x + 2.0) - ground) / 2.0;
    float rock = 0.0;
    float foot = ground;
    float kind = 0.0;
    vec3 n = normalize(vec3(slope, -1.0, 0.55));
    for (int i = 0; i < 12; i++)
    {
        vec4 r = u_rocks[i];
        float d = (x - r.x) / r.y;
        if (abs(d) < 1.0 && r.z > 0.0)
        {
            float a = pow(abs(d), 3.0);
            float lump = (noise(vec2(x * 0.05, r.w * 9.0)) - 0.5) * 0.10 * (1.0 - a);
            float t = foot - r.z * (pow(1.0 - a, 0.55) + lump);
            if (t < ground)
            {
                ground = t;
                rock = 1.0;
                kind = r.w;
                float up = clamp((y - t) / r.z, 0.0, 1.0);
                n = normalize(vec3(d * 1.25 * sqrt(abs(d)) + (noise(vec2(x, y) * 0.045 + kind * 5.0) - 0.5) * 1.3, -1.05 + 1.25 * up + (noise(vec2(x, y) * 0.05 + kind * 3.0 + 40.0) - 0.5) * 0.9, 0.62));
            }
        }
    }
    float deep = y - ground;
    float below = y - foot;
    // blades of grass stand over the edge
    float blade = 0.0;
    if (u_line.z > 0.0)
    {
        float sway = sin(u_line.w * 1.7 + x * 0.02) * 2.2;
        float bx = x + sway * clamp(-deep / 16.0, 0.0, 1.0);
        float b1 = abs(fract(bx * 0.155) - 0.5) * 2.0;
        float b2 = abs(fract(bx * 0.101 + 0.37) - 0.5) * 2.0;
        float tall1 = 9.0 + 12.0 * hash(vec2(floor(bx * 0.155), 1.0));
        float tall2 = 7.0 + 17.0 * hash(vec2(floor(bx * 0.101 + 0.37), 2.0));
        float up = max(tall1 * (1.0 - b1), tall2 * (1.0 - b2)) * u_line.z * (1.0 - 0.7 * rock);
        blade = up;
    }
    if (deep < -blade - 0.6) discard;
    float cover = smoothstep(-blade - 0.6, -blade + 0.6, deep);
    vec3 sun = normalize(vec3(u_light.xy, 0.50));
    vec3 c;
    float grain = noise(vec2(x, y) * 0.30) * 0.5 + noise(vec2(x, y) * 0.09) * 0.5;
    float k = max(0.0, dot(n, sun));
    if (rock > 0.5 && below < 6.0)
    {
        c = mix(u_soil[1], u_soil[0], 0.35 + 0.3 * hash(vec2(kind, 4.0))) * (0.66 + 0.5 * grain);
        float crack = noise(vec2(x * 0.045 + noise(vec2(y * 0.05, kind)) * 1.6, y * 0.035 + kind * 11.0));
        c *= 1.0 - 0.45 * smoothstep(0.035, 0.0, abs(crack - 0.5));
        c *= 0.86 + 0.24 * noise(vec2(x * 0.02, y * 0.16 + kind));
        c = c * (0.42 + 0.20 * clamp(-n.y, 0.0, 1.0)) + c * u_soil[3] * k * 1.25;
        c *= 1.0 - 0.55 * exp(-max(0.0, -below) / 12.0);
        if (u_line.z > 0.0) c = mix(c, u_soil[0] * (0.55 + 0.75 * k), 0.8 * smoothstep(9.0, 2.0, deep + 10.0 * noise(vec2(x * 0.11, kind))));
    }
    else
    {
        float turf = mix(13.0, 30.0, u_line.z) + 15.0 * noise(vec2(x * 0.045, 2.0));
        float lower = smoothstep(turf - 5.0, turf + 5.0, below);
        vec3 top = u_soil[0] * (0.62 + 0.62 * grain);
        if (u_line.z > 0.0)
        {
            top *= 0.70 + 0.55 * smoothstep(20.0, -12.0, deep) + 0.22 * (hash(vec2(floor(x * 0.155), 3.0)) - 0.5);
            vec2 cell = floor(vec2(x, y) / 23.0);
            vec2 at = (fract(vec2(x, y) / 23.0) - 0.5 - (vec2(hash(cell), hash(cell + 9.0)) - 0.5) * 0.6) * 23.0;
            float petal = smoothstep(0.9, -0.9, length(at) - 3.0 - 0.9 * cos(atan(at.y, at.x) * 5.0)) * step(0.80, hash(cell + 4.0)) * step(below, turf - 6.0);
            vec3 tint = mix(vec3(1.0, 0.93, 0.95), vec3(1.0, 0.56, 0.62), step(0.5, hash(cell + 2.0)));
            top = mix(top, mix(tint, vec3(1.0, 0.82, 0.25), step(length(at), 1.5)), petal);
        }
        float layer = noise(vec2(x * 0.004, below * 0.055 + 3.0));
        vec3 body = mix(u_soil[1], u_soil[2], clamp(below / 190.0, 0.0, 1.0)) * (0.72 + 0.30 * grain + 0.34 * layer);
        vec2 stone = floor(vec2(x + 31.0 * floor(below / 34.0), below) / vec2(58.0, 34.0));
        vec2 inst = fract(vec2(x + 31.0 * floor(below / 34.0), below) / vec2(58.0, 34.0)) - 0.5;
        float peb = smoothstep(0.34, 0.28, length(inst * vec2(1.0, 1.25) + (vec2(hash(stone), hash(stone + 5.0)) - 0.5) * 0.3)) * step(0.72, hash(stone + 7.0));
        body = mix(body, body * 1.35 + 0.02, peb * 0.7);
        c = mix(top * (0.50 + u_soil[3] * (0.25 + 0.75 * k)), body * (0.62 + 0.38 * u_soil[3] * exp(-below / 90.0)), lower);
        c *= 1.0 - 0.38 * exp(-abs(below - turf - 4.0) / 5.0);
    }
    // light along the edge
    c += u_soil[3] * u_soil[0] * 0.55 * exp(-max(0.0, deep + blade * 0.4) / 2.6) * (0.35 + 0.65 * k);
    for (int i = 0; i < 10; i++)
    {
        vec2 q = (v_place - u_dark[i].xy) / vec2(u_dark[i].z, u_dark[i].z * 0.30);
        c *= 1.0 - u_dark[i].w * exp(-dot(q, q));
    }
    c = mix(c, u_soil[2] * 0.30, u_light.z);
    gl_FragColor = vec4(c, cover);
}
