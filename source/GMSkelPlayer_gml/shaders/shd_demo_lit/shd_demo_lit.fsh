#ifdef GL_OES_standard_derivatives
#extension GL_OES_standard_derivatives : enable
#endif
// A character of GMSkelPlayer with light: a second page says how each point leans and where it glows. The page turns with the bones,
// so the direction of the picture on the screen is worked out from how the coordinates change from one pixel to the next.
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform sampler2D u_lean;
uniform vec4 u_set;       // use the lean page, bone view 0 to 1, haze, glow
uniform vec4 u_lamp;      // x, y, reach, power
uniform vec4 u_flash;     // the same, for shots and hits
uniform vec3 u_flash_tint;
uniform vec4 u_cut;       // x of a cut, side to keep (0: all), storm light, time
uniform vec4 u_sweep;     // the bone view shows between x and y
uniform vec4 u_sun;       // where the light comes from, and its power
uniform vec3 u_sun_tint;
uniform vec3 u_fill;      // light from the sky
uniform vec3 u_bounce;    // light that the sea or the ground throws back
uniform vec3 u_haze;      // the colour of far away

vec3 light(vec4 lamp, vec3 n, vec3 tint)
{
    vec3 d = vec3(lamp.xy - v_place, 70.0);
    float far = length(d);
    float k = max(0.0, dot(n, d / far)) * lamp.w / (1.0 + far * far / (lamp.z * lamp.z));
    return tint * k;
}

void main()
{
    vec4 t = texture2D(gm_BaseTexture, v_uv);
    if (t.a < 0.01) discard;
    if (u_cut.y != 0.0 && (v_place.x - u_cut.x) * u_cut.y < 0.0) discard;
    vec3 lean = texture2D(u_lean, v_uv).rgb;
    vec3 n = vec3(0.0, 0.0, 1.0);
    if (u_set.x > 0.5)
    {
        vec2 a = lean.xy * 2.0 - 1.0;
#if !defined(GL_ES) || defined(GL_OES_standard_derivatives)
        vec2 px = vec2(dFdx(v_uv.x), dFdy(v_uv.x));
        vec2 py = vec2(dFdx(v_uv.y), dFdy(v_uv.y));
        vec2 sx = vec2(dFdx(v_place.x), dFdy(v_place.x));
        vec2 sy = vec2(dFdx(v_place.y), dFdy(v_place.y));
        // the change of the coordinates along the scene's x and y
        float det = sx.x * sy.y - sx.y * sy.x;
        vec2 gu = vec2(px.x * sy.y - px.y * sy.x, px.y * sx.x - px.x * sx.y) / (abs(det) < 0.0000001 ? 1.0 : det);
        vec2 gv = vec2(py.x * sy.y - py.y * sy.x, py.y * sx.x - py.x * sx.y) / (abs(det) < 0.0000001 ? 1.0 : det);
        vec2 s = normalize(gu + vec2(0.0000001)) * a.x + normalize(gv + vec2(0.0000001)) * a.y;
#else
        vec2 s = a * 0.5;
#endif
        n = vec3(s, sqrt(max(0.05, 1.0 - dot(s, s))));
    }
    vec3 skin = t.rgb;
    vec3 moon = normalize(u_sun.xyz);
    float k = max(0.0, dot(n, moon));
    vec3 lit = u_fill * (1.0 - 0.45 * n.y) + u_sun_tint * k * u_sun.w;
    lit += u_bounce * max(0.0, dot(n, vec3(-u_sun.x, 0.55, 0.30)));
    lit += light(u_lamp, n, vec3(1.0, 0.62, 0.28)) + light(u_flash, n, u_flash_tint) + vec3(0.8, 0.9, 1.0) * u_cut.z * (0.4 + k);
    vec3 c = skin * lit;
    float wet = pow(max(0.0, dot(n, normalize(moon + vec3(0.0, 0.0, 1.0)))), 26.0);
    vec3 fd = normalize(vec3(u_lamp.xy - v_place, 70.0));
    float warm = pow(max(0.0, dot(n, normalize(fd + vec3(0.0, 0.0, 1.0)))), 22.0) * u_lamp.w / (1.0 + dot(u_lamp.xy - v_place, u_lamp.xy - v_place) / (u_lamp.z * u_lamp.z));
    if (u_set.x > 0.5) c += (u_sun_tint * 0.8 + 0.2) * wet * 0.54 * u_sun.w + vec3(1.0, 0.7, 0.4) * warm * 0.30;
    float rim = pow(1.0 - n.z, 3.0) * max(0.0, dot(n.xy, normalize(u_sun.xy + vec2(0.0001))));
    if (u_set.x > 0.5) c += u_sun_tint * rim * 0.90;
    c = mix(c, u_haze, u_set.z);
    c += skin * lean.b * u_set.w * step(0.5, u_set.x);
    // the bone view: a dark print of the picture under the bones
    float bones = u_set.y * smoothstep(u_sweep.x - 1.0, u_sweep.x + 1.0, v_place.x) * smoothstep(u_sweep.y + 1.0, u_sweep.y - 1.0, v_place.x);
    float grey = dot(c, vec3(0.3, 0.5, 0.2));
    c = mix(c, vec3(0.02, 0.07, 0.14) + vec3(0.10, 0.34, 0.50) * grey, bones * 0.88);
    float line = 0.0;
    if (u_cut.y != 0.0) line = exp(-abs(v_place.x - u_cut.x) / 7.0);
    c += vec3(1.0, 0.95, 0.8) * line * 1.4;
    gl_FragColor = vec4(c, t.a) * vec4(v_colour.rgb, v_colour.a);
}
