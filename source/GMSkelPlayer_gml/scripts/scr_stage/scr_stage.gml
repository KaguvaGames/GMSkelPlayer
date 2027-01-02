// What the pages with a landscape share: the surfaces, the glow of the last step, the light of the characters and the view of their bones.
// A scene is drawn in units: the view is 720 of them high. cam = [middle x, middle y, zoom].

function DemoStage() constructor
{
    static uniform = function(_shader, _names)
    {
        var _r = { shader: _shader };
        for (var _i = 0; _i < array_length(_names); _i++) variable_struct_set(_r, _names[_i], shader_get_uniform(_shader, "u_" + _names[_i]));
        return _r;
    };
    p_lit = uniform(shd_demo_lit, ["set", "lamp", "flash", "flash_tint", "cut", "sweep", "sun", "sun_tint", "fill", "bounce", "haze"]);
    p_lit.lean = shader_get_sampler_index(shd_demo_lit, "u_lean");
    p_blur = uniform(shd_demo_blur, ["step"]);
    p_post = uniform(shd_demo_post, ["ring", "look"]);
    p_post.soft = shader_get_sampler_index(shd_demo_post, "u_soft");
    scene = -1; copy = -1; soft = -1; soft2 = -1;
    cam = [640, 360, 1]; view = [1280, 720];
    time = 0; see = 0; sweep = [-10000, 10000];
    bleed = [0.66, 0.40, 0.50];                // from how bright a point glows, how much, and how dark the corners are
    swings = {};                               // the bones with physics, for the bone view
    // where the light comes from and its power, its colour, the light from the sky, from the ground, and the haze far away
    light = { sun: [-0.55, -0.62, 0.42, 0.92], tint: [0.62, 0.86, 0.98], fill: [0.10, 0.17, 0.27], bounce: [0.09, 0.165, 0.18], haze: [0.13, 0.27, 0.36] };

    static light_set = function()
    {
        shader_set_uniform_f_array(p_lit.sun, light.sun);
        shader_set_uniform_f_array(p_lit.sun_tint, light.tint);
        shader_set_uniform_f_array(p_lit.fill, light.fill);
        shader_set_uniform_f_array(p_lit.bounce, light.bounce);
        shader_set_uniform_f_array(p_lit.haze, light.haze);
    };

    /// The shader of the characters, with the light of this scene alone. _lean: the sprite that says how the surface leans, or -1.
    static lit = function(_lean, _haze = 0, _glow = 1, _lamp = undefined)
    {
        shader_set(shd_demo_lit);
        light_set();
        if (_lean != -1) texture_set_stage(p_lit.lean, sprite_get_texture(_lean, 0));
        shader_set_uniform_f(p_lit.set, _lean == -1 ? 0 : 1, see, _haze, _glow);
        if (_lamp == undefined) shader_set_uniform_f(p_lit.lamp, 0, 0, 1, 0);
        else shader_set_uniform_f(p_lit.lamp, _lamp[0], _lamp[1], _lamp[2], _lamp[3]);
        shader_set_uniform_f(p_lit.flash, 0, 0, 1, 0);
        shader_set_uniform_f(p_lit.flash_tint, 1, 1, 1);
        shader_set_uniform_f(p_lit.cut, 0, 0, 0, time);
        shader_set_uniform_f(p_lit.sweep, sweep[0], sweep[1], _lean == -1 ? 1 : sprite_get_width(_lean) / sprite_get_height(_lean), 0);
    };

    static quad = function(_x0, _y0, _x1, _y1, _u1 = 1, _v1 = 1)
    {
        draw_primitive_begin(pr_trianglestrip);
        draw_vertex_texture(_x0, _y0, 0, 0);
        draw_vertex_texture(_x1, _y0, _u1, 0);
        draw_vertex_texture(_x0, _y1, 0, _v1);
        draw_vertex_texture(_x1, _y1, _u1, _v1);
        draw_primitive_end();
    };

    /// The bones of a character as light: blue for those that only the animation moves, orange for those with physics.
    static draw_bones = function(_ch, _only)
    {
        var _names = skelplayer_get_bones(_ch.skeleton), _i, _p, _q, _s, _l, _n = array_length(_names), _w;
        var _key = string(_n), _all = _ch.skeleton.con;
        if (!variable_struct_exists(swings, _key))
        {
            var _list = array_create(_n, false);
            for (_i = 0; _i < array_length(_all); _i++) if (_all[_i].type == __SKP_CON_PHYSICS) _list[_all[_i].bone] = true;
            swings[$ _key] = _list;
        }
        var _swing = swings[$ _key];
        gpu_set_blendmode(bm_add);
        for (_i = 0; _i < _n; _i++)
        {
            _l = _ch.skeleton.bone_length[_i];
            if (_l <= 0) continue;
            _p = skelplayer_bone_get_position(_ch, _names[_i]);
            if (_p[0] < sweep[0] || _p[0] > sweep[1] || _p[1] > _only) continue;
            _q = skelplayer_bone_get_position(_ch, _names[_i], _l);
            _s = _swing[_i];
            draw_set_colour(_s ? make_colour_rgb(255, 150, 50) : make_colour_rgb(70, 220, 255));
            _w = point_distance(_p[0], _p[1], _q[0], _q[1]);
            var _a = point_direction(_p[0], _p[1], _q[0], _q[1]), _mx = lerp(_p[0], _q[0], 0.18), _my = lerp(_p[1], _q[1], 0.18), _dx = lengthdir_x(min(10, _w * 0.15), _a + 90), _dy = lengthdir_y(min(10, _w * 0.15), _a + 90);
            draw_set_alpha(0.85 * see);
            draw_triangle(_p[0], _p[1], _mx + _dx, _my + _dy, _mx - _dx, _my - _dy, false);
            draw_triangle(_q[0], _q[1], _mx + _dx, _my + _dy, _mx - _dx, _my - _dy, false);
            draw_set_alpha(see);
            draw_circle(_p[0], _p[1], 3.8, false);
        }
        gpu_set_blendmode(bm_normal);
        draw_set_alpha(1);
        draw_set_colour(c_white);
    };

    static surfaces = function(_w, _h)
    {
        var _n = 4 * demo_sharp(), _q = [[scene, _w, _h], [copy, _w, _h], [soft, floor(_w / _n), floor(_h / _n)], [soft2, floor(_w / _n), floor(_h / _n)]];
        for (var _i = 0; _i < 4; _i++)
        {
            var _s = _q[_i][0];
            if (surface_exists(_s) && (surface_get_width(_s) != _q[_i][1] || surface_get_height(_s) != _q[_i][2])) surface_free(_s);
            if (!surface_exists(_s)) _s = surface_create(max(1, _q[_i][1]), max(1, _q[_i][2]));
            _q[_i][0] = _s;
        }
        scene = _q[0][0]; copy = _q[1][0]; soft = _q[2][0]; soft2 = _q[3][0];
    };

    /// Starts a picture of _w by _h units of the GUI, with _k points for each.
    static open = function(_w, _h, _k, _jx = 0, _jy = 0)
    {
        var _pw = max(16, round(_w * _k)), _ph = max(16, round(_h * _k)), _z = cam[2] * _ph / 720;
        view = [_w / _h * 720, 720];
        surfaces(_pw, _ph);
        old_world = matrix_get(matrix_world);
        old_filter = gpu_get_texfilter();
        gpu_set_texfilter(true);
        surface_set_target(scene);
        draw_clear(c_black);
        matrix_set(matrix_world, matrix_build(_pw / 2 - (cam[0] + _jx) * _z, _ph / 2 - (cam[1] + _jy) * _z, 0, 0, 0, 0, _z, _z, 1));
        draw_set_colour(c_white);
        draw_set_alpha(1);
        blend_over();
    };

    static blend_over = function() { gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha); };

    /// What can be seen of the scene: left, top, right, bottom.
    static seen = function()
    {
        var _a = view[0] / 2 / cam[2] + 24, _b = view[1] / 2 / cam[2] + 24;
        return [cam[0] - _a, cam[1] - _b, cam[0] + _a, cam[1] + _b];
    };

    static close = function(_w, _h, _ring = [0.5, 0.5, 0, 0])
    {
        gpu_set_blendmode(bm_normal);
        matrix_set(matrix_world, old_world);
        surface_reset_target();
        finish(_w, _h, _ring);
        gpu_set_texfilter(old_filter);
    };

    /// The bright parts, blurred twice, and the finished picture on the screen.
    static finish = function(_w, _h, _ring)
    {
        gpu_set_blendenable(false);
        for (var _i = 0; _i < 4; _i++)
        {
            surface_set_target(_i mod 2 ? soft : soft2);
            shader_set(shd_demo_blur);
            var _r = _i < 2 ? 1.2 : 3.2, _sw = surface_get_width(soft), _sh = surface_get_height(soft);
            shader_set_uniform_f(p_blur.step, _i mod 2 ? 0 : _r / _sw, _i mod 2 ? _r / _sh : 0, _i == 0 ? bleed[0] : 0);
            draw_surface_stretched(_i == 0 ? scene : (_i mod 2 ? soft2 : soft), 0, 0, _sw, _sh);
            shader_reset();
            surface_reset_target();
        }
        shader_set(shd_demo_post);
        texture_set_stage(p_post.soft, surface_get_texture(soft));
        shader_set_uniform_f(p_post.ring, _ring[0], _ring[1], _ring[2], _ring[3]);
        shader_set_uniform_f(p_post.look, _w / _h, bleed[1], bleed[2], 1);
        draw_surface_stretched(scene, 0, 0, _w, _h);
        shader_reset();
        gpu_set_blendenable(true);
    };

    static free_surfaces = function()
    {
        var _q = [scene, copy, soft, soft2];
        for (var _i = 0; _i < 4; _i++) if (surface_exists(_q[_i])) surface_free(_q[_i]);
    };
}

/// 0 before _a, 1 after _b, soft in between.
function demo_ease(_a, _b, _t)
{
    var _k = clamp((_t - _a) / (_b - _a), 0, 1);
    return _k * _k * (3 - 2 * _k);
}

/// A number from 0 to 1 that always belongs to _n.
function demo_hash(_n)
{
    return frac(abs(sin(_n * 12.9898 + 4.1) * 437.585));
}

/// A camera or anything else through points [time, value, value...], with soft moves between them.
function demo_path(_points, _t)
{
    var _i = 0, _n = array_length(_points), _r = [];
    while (_i < _n - 2 && _t > _points[_i + 1][0]) _i++;
    var _a = _points[_i], _b = _points[min(_i + 1, _n - 1)], _k = demo_ease(_a[0], max(_a[0] + 0.001, _b[0]), _t);
    for (var _j = 1; _j < array_length(_a); _j++) array_push(_r, lerp(_a[_j], _b[_j], _k));
    return _r;
}
