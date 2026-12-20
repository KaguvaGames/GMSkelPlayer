varying vec2 v_place;
varying vec4 v_light;
varying vec3 v_dark;

uniform float u_page;   // 1.0 when the page is already multiplied by its alpha

void main()
{
    vec4 t = texture2D(gm_BaseTexture, v_place);
    vec3 c = mix(t.rgb * t.a, t.rgb, u_page);
    // Bright parts take the light colour, dark parts the dark one.
    gl_FragColor = vec4(c * v_light.rgb + (vec3(t.a) - c) * v_dark, t.a) * v_light.a;
}
