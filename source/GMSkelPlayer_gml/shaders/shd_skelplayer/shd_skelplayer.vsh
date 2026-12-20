attribute vec4 in_Position;       // x, y, and the place on the page
attribute vec3 in_TextureCoord;   // colour and dark colour as GameMaker's numbers, alpha

varying vec2 v_place;
varying vec4 v_light;
varying vec3 v_dark;

uniform vec4 u_tint;

vec3 colour(float c)
{
    float blue = floor(c / 65536.0);
    float rest = c - blue * 65536.0;
    float green = floor(rest / 256.0);
    return vec3(rest - green * 256.0, green, blue) / 255.0;
}

void main()
{
    gl_Position = gm_Matrices[MATRIX_WORLD_VIEW_PROJECTION] * vec4(in_Position.xy, 0.0, 1.0);
    v_place = in_Position.zw;
    v_light = vec4(colour(in_TextureCoord.x), in_TextureCoord.z) * u_tint;
    v_dark = colour(in_TextureCoord.y) * u_tint.rgb;
}
