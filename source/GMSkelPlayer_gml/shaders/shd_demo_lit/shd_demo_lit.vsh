attribute vec3 in_Position;
attribute vec4 in_Colour;
attribute vec2 in_TextureCoord;

varying vec2 v_uv;
varying vec2 v_place;
varying vec4 v_colour;
varying vec4 v_turn;    // these two are for phones and browsers, see the pixel shader
varying vec3 v_page;

// The place in the scene goes to the pixel shader: the lights, the waves and the reflections are worked out there.
void main()
{
    gl_Position = gm_Matrices[MATRIX_WORLD_VIEW_PROJECTION] * vec4(in_Position, 1.0);
    v_uv = in_TextureCoord;
    v_place = in_Position.xy;
    v_turn = vec4(in_TextureCoord.x * in_Position.xy, in_TextureCoord.y * in_Position.xy);
    v_page = vec3(in_TextureCoord * in_TextureCoord, in_TextureCoord.x * in_TextureCoord.y);
    v_colour = in_Colour;
}
