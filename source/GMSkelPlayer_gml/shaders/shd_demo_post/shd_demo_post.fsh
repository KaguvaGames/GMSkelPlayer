// The last step: the bright parts bleed, the roar bends the picture in a ring, the corners are darker.
#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform sampler2D u_soft;
uniform vec4 u_ring;      // middle (0 to 1), radius, strength
uniform vec4 u_look;      // shape of the view, bleed, dark corners, fade to black

void main()
{
    vec2 d = v_uv - u_ring.xy;
    d.x *= u_look.x;
    float r = length(d);
    float k = exp(-pow((r - u_ring.z) / 0.055, 2.0)) * u_ring.w;
    vec2 push = d / max(r, 0.001) * k * 0.035;
    push.x /= u_look.x;
    vec2 uv = clamp(v_uv - push, vec2(0.001), vec2(0.999));
    vec3 c = texture2D(gm_BaseTexture, uv).rgb;
    c.r = mix(c.r, texture2D(gm_BaseTexture, uv - push * 0.4).r, step(0.001, k));
    c += texture2D(u_soft, uv).rgb * u_look.y;
    c = c / (1.0 + max(vec3(0.0), c - 0.78) * 0.55);
    vec2 e = v_uv - 0.5;
    c *= 1.0 - u_look.z * smoothstep(0.18, 0.62, dot(e, e) * 1.5);
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.30);
    gl_FragColor = vec4(c * u_look.w, 1.0);
}
