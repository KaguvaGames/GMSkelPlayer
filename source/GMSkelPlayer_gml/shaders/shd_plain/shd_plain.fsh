varying vec2 v_place;
varying vec4 v_colour;

void main()
{
    gl_FragColor = v_colour * texture2D(gm_BaseTexture, v_place);
}
