#ifdef GL_ES
precision highp float; // phones start with half precision, which ends at 65504
#endif
varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;

uniform vec3 u_step;      // one step of the blur, and where bright begins (0: everything)

vec3 take(vec2 p)
{
    vec3 c = texture2D(gm_BaseTexture, p).rgb;
    float m = max(c.r, max(c.g, c.b));
    return u_step.z > 0.0 ? c * smoothstep(u_step.z, 1.0, m) : c;
}

void main()
{
    vec3 c = take(v_uv) * 0.20;
    for (int i = 1; i < 6; i++)
    {
        float k = float(i);
        c += (take(v_uv + u_step.xy * k) + take(v_uv - u_step.xy * k)) * 0.205 * exp(-k * k / 11.0);
    }
    gl_FragColor = vec4(c, 1.0);
}
