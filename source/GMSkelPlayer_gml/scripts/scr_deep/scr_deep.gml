// The deep sea: jellyfish of 106 bones, 100 of them with physics. They swim to the light; the pointer moves it.

function JellyScene() : DemoStage() constructor
{
    sk = skelplayer_load("jelly.json");
    problem = sk == undefined ? skelplayer_get_error() : "";
    ready = false;
    clip = undefined;
    p_deep = uniform(shd_demo_deep, ["time", "cam", "orb"]);
    dot = demo_soft_dot();
    bleed = [0.50, 0.55, 0.55];
    // bell, arms, threads, the light inside
    static hues = [[[90, 190, 255], [255, 130, 200], [90, 240, 255], [120, 255, 240]], [[255, 130, 190], [255, 190, 120], [255, 120, 220], [255, 190, 150]],
                   [[150, 120, 255], [110, 220, 255], [190, 130, 255], [220, 170, 255]], [[90, 230, 190], [200, 255, 150], [90, 255, 190], [200, 255, 170]]];

    static is_ready = function() { return skelplayer_is_ready(sk); };

    static add = function(_x, _y, _size, _hue, _phase)
    {
        var _c = skelplayer_create(sk, _x, _y), _h = hues[_hue], _i, _slots = skelplayer_get_slots(sk);
        for (_i = 0; _i < array_length(_slots); _i++)
        {
            var _n = _slots[_i], _k = _n == "bell" ? 0 : (string_pos("frill", _n) == 1 ? 1 : (string_pos("thread", _n) == 1 ? 2 : (_n == "organs" ? 3 : -1)));
            if (_k >= 0) skelplayer_set_slot_colour(_c, _n, make_colour_rgb(_h[_k][0], _h[_k][1], _h[_k][2]), _k == 2 ? 0.75 : (_k == 3 ? 0.45 : (_k == 0 ? 0.85 : 1)));
            if (_n == "shine") skelplayer_set_slot_colour(_c, _n, make_colour_rgb(190, 230, 255), 0.55);
        }
        skelplayer_play(_c, "swim");
        skelplayer_set_time(_c, _phase);
        _c.xscale = _size; _c.yscale = _size;
        var _j = { ch: _c, px: _x, py: _y, vx: 0, vy: 0, head: 90, size: _size, to: [0, 0], lag: _phase, hunt: 1 };
        array_push(jellies, _j);
        return _j;
    };

    static start = function()
    {
        jellies = []; orb = [800, 300]; orb_last = [800, 300]; trail = []; far = []; specks = []; bone_view = false; glare = 1;
        add(560, 330, 0.80, 0, 0);
        add(1010, 470, 0.42, 1, 0.7);
        add(250, 560, 0.34, 2, 1.2);
        for (var _i = 0; _i < 14; _i++) array_push(far, [random_range(-500, 1800), random_range(-200, 900), 0.09 + 0.15 * (_i / 14), random(1.8), irandom(3), random_range(-14, 14)]);
        repeat (170) array_push(specks, [random(1600), random(1000), random_range(0.3, 1.5), random(6.28), random_range(0.5, 2.2)]);
        if (clip == undefined) clip = skelplayer_clip_create(sk, "swim", undefined, 30);
        ready = true;
    };

    static update = function(_dt)
    {
        var _i, _j, _b;
        time += _dt;
        for (_i = 0; _i < array_length(jellies); _i++)
        {
            _j = jellies[_i];
            // each has its own place near the light, so that they don't cross
            var _gx = _i == 0 ? orb[0] : _j.to[0], _gy = _i == 0 ? orb[1] : _j.to[1];
            if (_i > 0)
            {
                _j.to[0] = orb[0] + (480 + 60 * _i) * sin(time * 0.23 + _i * 2.4) * (_i == 1 ? 1 : -1);
                _j.to[1] = orb[1] + 190 * cos(time * 0.31 + _i * 1.7) + 40;
            }
            var _far = point_distance(_j.px, _j.py, _gx, _gy), _dir = point_direction(_j.px, _j.py, _gx, _gy);
            _j.head += angle_difference(_dir, _j.head) * (1 - exp(-_dt * 1.9 * clamp(_far / 130, 0, 1)));
            var _beat = skelplayer_get_time(_j.ch), _push = _beat > 0.05 && _beat < 0.50 ? sin((_beat - 0.05) / 0.45 * pi) : 0;
            _j.vx += lengthdir_x(1150, _j.head) * _push * _dt * _j.hunt * clamp(_far / 220, 0.10, 1.25);
            _j.vy += lengthdir_y(1150, _j.head) * _push * _dt * _j.hunt * clamp(_far / 220, 0.10, 1.25);
            for (var _q = 0; _q < array_length(jellies); _q++) if (_q != _i)        // they keep out of each other's way
            {
                var _o = jellies[_q], _gap = point_distance(_o.px, _o.py, _j.px, _j.py), _room = 210 * (_o.size + _j.size) + 60;
                if (_gap < _room && _gap > 1)
                {
                    var _shove = (1 - _gap / _room) * 900 * _dt * _o.size / _j.size;
                    _j.vx += (_j.px - _o.px) / _gap * _shove;
                    _j.vy += (_j.py - _o.py) / _gap * _shove;
                }
            }
            _j.vx *= exp(-_dt * 1.25);
            _j.vy *= exp(-_dt * 1.25);
            _j.px += _j.vx * _dt;
            _j.py += (_j.vy + 9) * _dt;
            _j.ch.x = _j.px; _j.ch.y = _j.py; _j.ch.angle = _j.head - 90;
            skelplayer_set_speed(_j.ch, clamp(0.75 + _far / 500, 0.75, 1.5));
            skelplayer_update(_j.ch, _dt);
        }
        for (_i = 0; _i < array_length(far); _i++)
        {
            _b = far[_i];
            _b[1] -= 26 * _b[2] * 5 * _dt;
            _b[0] += sin(time * 0.4 + _i) * 7 * _dt;
            if (_b[1] < -260) { _b[1] = 1000; _b[0] = cam[0] + random_range(-900, 900); }
        }
        for (_i = 0; _i < array_length(specks); _i++)
        {
            _b = specks[_i];
            _b[0] += (8 * sin(time * 0.5 + _b[3])) * _dt;
            _b[1] += (5 * _b[2] + 7 * sin(time * 0.7 + _b[3] * 2)) * _dt;
        }
        array_push(trail, [orb[0] + random_range(-5, 5), orb[1] + random_range(-5, 5), random_range(-14, 14), random_range(-26, 4), 1.3]);
        for (_i = array_length(trail) - 1; _i >= 0; _i--)
        {
            _b = trail[_i];
            _b[0] += _b[2] * _dt; _b[1] += _b[3] * _dt; _b[4] -= _dt;
            if (_b[4] <= 0) array_delete(trail, _i, 1);
        }
        see = clamp(see + (bone_view ? _dt : -_dt) * 2, 0, 1);
    };

    static draw = function(_w, _h, _k)
    {
        var _i, _b, _s;
        open(_w, _h, _k);
        _s = seen();
        gpu_set_blendenable(false);
        shader_set(shd_demo_deep);
        shader_set_uniform_f(p_deep.time, time);
        shader_set_uniform_f(p_deep.cam, cam[0], cam[1], 0, 0);
        shader_set_uniform_f(p_deep.orb, orb[0], orb[1], 120, glare * (1 + 0.12 * sin(time * 7)));
        quad(_s[0], _s[1], _s[2], _s[3]);
        shader_reset();
        gpu_set_blendenable(true);
        static dim = [make_colour_rgb(50, 130, 190), make_colour_rgb(170, 80, 150), make_colour_rgb(110, 90, 200), make_colour_rgb(50, 160, 140)];
        for (_i = 0; _i < array_length(far); _i++)
        {
            _b = far[_i];
            var _slow = 1 - _b[2] * 3.2;
            far_draw(time + _b[3], _b[0] + (cam[0] - 640) * _slow, _b[1], _b[2], _b[5] + 6 * sin(time * 0.5 + _i), dim[_b[4]], 0.30 + _b[2] * 1.6);
        }
        gpu_set_blendmode(bm_add);
        for (_i = 0; _i < array_length(specks); _i++)
        {
            _b = specks[_i];
            var _x = _s[0] + ((_b[0] - cam[0] * 0.4 * _b[2] + 100000) mod (_s[2] - _s[0])), _y = _s[1] + ((_b[1] - cam[1] * 0.4 * _b[2] + 100000) mod (_s[3] - _s[1]));
            var _near = exp(-point_distance(_x, _y, orb[0], orb[1]) / 130);
            draw_sprite_ext(dot, 0, _x, _y, _b[4] * 0.07, _b[4] * 0.07, 0, merge_colour(make_colour_rgb(110, 200, 230), make_colour_rgb(255, 200, 120), _near), 0.35 + 0.6 * _near);
        }
        for (_i = 0; _i < array_length(trail); _i++)
        {
            _b = trail[_i];
            draw_sprite_ext(dot, 0, _b[0], _b[1], 0.10 + 0.10 * _b[4], 0.10 + 0.10 * _b[4], 0, make_colour_rgb(255, 176, 90), min(1, _b[4]));
        }
        blend_over();
        for (_i = array_length(jellies) - 1; _i >= 0; _i--) skelplayer_draw(jellies[_i].ch);
        gpu_set_blendmode(bm_add);
        draw_sprite_ext(dot, 0, orb[0], orb[1], 4.4, 4.4, 0, make_colour_rgb(255, 150, 60), 0.40 * glare);
        draw_sprite_ext(dot, 0, orb[0], orb[1], 1.1, 1.1, 0, make_colour_rgb(255, 226, 170), glare);
        draw_sprite_ext(dot, 0, orb[0], orb[1], 0.55, 0.55, 0, c_white, glare);
        if (see > 0) for (_i = 0; _i < array_length(jellies); _i++) draw_bones(jellies[_i].ch, 100000);
        close(_w, _h);
    };

    /// A recorded jellyfish far away. The clip sets the world itself, so the camera is added here by hand.
    static far_draw = function(_t, _x, _y, _size, _angle, _colour, _alpha)
    {
        var _old = matrix_get(matrix_world), _z = _old[0];
        skelplayer_clip_draw(clip, _t, _old[12] + _x * _z, _old[13] + _y * _z, _size * _z, _size * _z, _angle, _colour, _alpha);
        matrix_set(matrix_world, _old);
    };

    static free = function()
    {
        free_surfaces();
        if (sprite_exists(dot)) sprite_delete(dot);
        skelplayer_clip_free(clip);
        skelplayer_free(sk);
    };
}

function demo_deep(_dt)
{
    var _d = global.demo;
    if (_d.deep == undefined) _d.deep = new JellyScene();
    var _s = _d.deep;
    if (_s.problem != "") { demo_text(20, 90, _s.problem, c_red); return; }
    if (!_s.ready) { if (!_s.is_ready()) return; _s.start(); }
    var _wide = _d.w > _d.h, _u = _d.h / 720, _by = _d.h - 60;
    _s.cam = [640, 360, _wide ? 1 : 0.72];
    if (_d.my > 60) _s.orb = [(_d.mx - _d.w / 2) / _u / _s.cam[2] + 640, (_d.my - _d.h / 2) / _u / _s.cam[2] + 360];
    _s.update(_dt);
    _s.draw(_d.w, _d.h, window_get_height() / _d.h * demo_sharp());
    _d.buttons = [];
    if (demo_button(12, _by, 110, 46, "bones", _s.bone_view) || keyboard_check_pressed(ord("B"))) _s.bone_view = !_s.bone_view;
    demo_text(_d.w - 14, _by + 22, _wide ? "Move the light: they follow. " + string(_s.sk.physics_count) + " bones with physics each" : "Move the light", c_white, 1.25, fa_right);
}
