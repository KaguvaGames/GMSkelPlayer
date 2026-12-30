// The first page of the demo: a kraken in the night sea. The kraken, the boat and Kip are characters of GMSkelPlayer; the sky and the sea
// are shaders. The files kraken.* and boat.* are made by tools/character/make_kraken.py.
// The scene is 1280 by 720 units, Y down. Pointer: aim. Click: shoot.

#macro KR_SEA 512          // the water line of the kraken
#macro KR_NEAR 634         // and of the boat

function KrakenScene() constructor
{
    static uniform = function(_shader, _names)
    {
        var _r = { shader: _shader };
        for (var _i = 0; _i < array_length(_names); _i++) variable_struct_set(_r, _names[_i], shader_get_uniform(_shader, "u_" + _names[_i]));
        return _r;
    };
    sk_kraken = skelplayer_load("kraken.json");
    sk_boat = skelplayer_load("boat.json");
    problem = sk_kraken == undefined || sk_boat == undefined ? skelplayer_get_error() : "";
    lean_kraken = sprite_add("kraken_n.png", 1, false, false, 0, 0);
    lean_boat = sprite_add("boat_n.png", 1, false, false, 0, 0);
    ready = false;
    p_sky = uniform(shd_demo_sky, ["time", "moon"]);
    p_lit = uniform(shd_demo_lit, ["set", "lamp", "flash", "flash_tint", "cut", "sweep"]);
    p_lit.lean = shader_get_sampler_index(shd_demo_lit, "u_lean");
    p_sea = uniform(shd_demo_sea, ["line", "view", "size", "hit", "under", "under_tint"]);
    p_blur = uniform(shd_demo_blur, ["step"]);
    p_post = uniform(shd_demo_post, ["ring", "look"]);
    p_post.soft = shader_get_sampler_index(shd_demo_post, "u_soft");
    scene = -1; copy = -1; soft = -1; soft2 = -1;
    skins = ["abyss", "magma", "pearl"];
    lights = [[0.35, 1.0, 0.95], [1.0, 0.55, 0.15], [0.75, 0.45, 1.0]];
    arms = ["back1", "back2", "back3", "far_l", "far_r", "near_l", "near_r", "mid_r", "mid_l"];
    time = 0; film_time = -1;
    cam = [640, 360, 1]; view = [1280, 720];
    swings = {};                        // the bones with physics, for the bone view

    static start = function()
    {
        var _i;
        monster = skelplayer_create(sk_kraken, 770, KR_SEA, "abyss");
        monster.xscale = 0.86;
        monster.yscale = 0.86;
        rig = skelplayer_create(sk_boat, 320, KR_NEAR, "rig");
        hull = skelplayer_create(sk_boat, 320, KR_NEAR, "hull");
        skelplayer_play(rig, "sail");
        skelplayer_play(hull, "sail");
        hero = skelplayer_create(global.demo.sk, 320, KR_NEAR, ["outfit/explorer", "hat/explorer"]);
        skelplayer_machine_start(hero, "hero");
        skelplayer_machine_set(hero, "aim", true);
        skelplayer_on(hero, "event", method(self, function(_ch, _e) { if (_e.name == "shoot") muzzle(); }));
        skelplayer_on(monster, "event", method(self, function(_ch, _e)
        {
            if (_e.name == "roar") { ring = 0.001; shake = 1; }
            if (_e.name == "slam") slam(_e.text);
        }));
        boat_x = 320; boat_y = 0; boat_turn = 0; tilt = 0; tilt_speed = 0; hop = 0; hop_speed = 0;
        state = "under"; clock = 0; next = 1.2; hits = 0; skin = 0; new_skin = -1; cut = 0;
        shots = []; drops = []; waves = [];
        repeat (4) array_push(waves, [0, 0, 9, 0]);
        bends = [];
        for (_i = 0; _i < array_length(arms); _i++) array_push(bends, [0, 0]);
        flash = [0, 0, 0]; flash_tint = [1, 0.8, 0.4];
        ring = -1; shake = 0; wait = 0; blink = 2; see = 0; sweep = [-400, -400]; bone_view = false; look = [320, 600]; aim = [900, 300];
        ready = true;
    };

    /// The height of a wave of the strip whose line is at _line; the shader has the same sum.
    static wave = function(_x, _line, _size)
    {
        var _w = sin(_x * 0.0105 + time * 0.9 + _line) + 0.55 * sin(_x * 0.0230 - time * 1.25 + _line * 2) + 0.25 * sin(_x * 0.051 + time * 2.1), _b = 0;
        for (var _i = 0; _i < 4; _i++) _b += waves[_i][1] * exp(-waves[_i][2] * 1.5) * 26 * exp(-power((abs(_x - waves[_i][0]) - waves[_i][2] * 330) / 46, 2));
        return _line + _w * _size * 0.5 - _b;
    };

    static splash = function(_x, _y, _power)
    {
        var _old = 0;
        for (var _i = 1; _i < 4; _i++) if (waves[_i][2] > waves[_old][2]) _old = _i;
        waves[_old] = [_x, _power, 0, 0];
        if (_power > 0.5) repeat (16) array_push(drops, [_x + random_range(-60, 60), _y - 6, random_range(-70, 70), random_range(-420, -60), random_range(40, 95), random_range(0.7, 1.5), 3]);
        repeat (round(14 + 190 * _power * _power))
        {
            var _a = random_range(50, 130), _v = random_range(120, 620) * (0.35 + 0.65 * _power);
            array_push(drops, [_x + random_range(-50, 50) * _power, _y, lengthdir_x(_v, _a), lengthdir_y(_v, _a), random_range(1.6, 3.2 + 4.5 * _power), random_range(0.7, 1.6), _y > 580]);
        }
    };

    static slam = function(_arm)
    {
        var _p = skelplayer_bone_get_position(monster, _arm + "_11"), _x = clamp(_p[0], 60, 1230);
        splash(_x, KR_SEA + 6, 1);
        shake = max(shake, 0.7);
        tilt_speed += 95 * exp(-abs(_x - boat_x) / 260);
    };

    static say = function(_what)
    {
        state = _what;
        clock = 0;
        if (_what == "rise") { skelplayer_play(monster, "rise", false, 0, 0, true); skelplayer_queue(monster, "calm", true, 0.35); }
        if (_what == "sink") skelplayer_play(monster, "sink", false, 0.3, 0, true);
        if (_what == "roar" || _what == "slam_l" || _what == "slam_r") { skelplayer_play_once(monster, _what, 1, 0.25); state = "calm"; }
    };

    static change = function(_skin)
    {
        if (new_skin >= 0 || _skin == skin) return;
        new_skin = _skin;
        cut = 200;
    };

    static shoot = function()
    {
        if (wait > 0) return;
        wait = 0.22;
        skelplayer_machine_fire(hero, "shoot");
    };

    /// The pose is new here, so the shot starts where the muzzle is drawn.
    static muzzle = function()
    {
        var _p = skelplayer_bone_get_position(hero, "muzzle"), _a = point_direction(_p[0], _p[1], aim[0], aim[1]);
        array_push(shots, [_p[0], _p[1], lengthdir_x(1250, _a), lengthdir_y(1250, _a), 0]);
        flash = [_p[0], _p[1], 0.55];
        flash_tint = [1, 0.75, 0.35];
    };

    static hit = function(_x, _y, _slot)
    {
        flash = [_x, _y, 2.2];
        flash_tint = [1, 0.70, 0.35];
        hits++;
        repeat (16)
        {
            var _a = random(360), _v = random_range(60, 380);
            array_push(drops, [_x, _y, lengthdir_x(_v, _a), lengthdir_y(_v, _a), random_range(1.2, 3), random_range(0.25, 0.7), 2]);
        }
        for (var _i = 0; _i < array_length(arms); _i++) if (arms[_i] == _slot) { bends[_i][1] += 330; return; }
        skelplayer_play_once(monster, "hurt", 2, 0.05);
    };

    static update = function(_dt)
    {
        var _i, _j, _s, _k;
        time += _dt;
        clock += _dt;
        wait -= _dt;
        for (_i = 0; _i < 4; _i++) waves[_i][2] += _dt;
        flash[2] *= exp(-_dt * 9);
        shake *= exp(-_dt * 1.5);
        if (ring > 0) { ring += _dt * 0.95; if (ring > 1.6) ring = -1; }
        // the boat floats: height and lean come from the wave under it
        var _y = wave(boat_x, KR_NEAR, 12), _lean = point_direction(boat_x - 110, wave(boat_x - 110, KR_NEAR, 12), boat_x + 110, wave(boat_x + 110, KR_NEAR, 12));
        if (_lean > 180) _lean -= 360;
        tilt_speed += (-tilt * 26 - tilt_speed * 2.0) * _dt;
        tilt += tilt_speed * _dt;
        boat_y += (_y - 22 - boat_y) * (1 - exp(-_dt * 7));
        if (abs(boat_y - _y) > 200) boat_y = _y;
        boat_turn += (_lean - boat_turn) * (1 - exp(-_dt * 6));
        var _boats = [rig, hull];
        for (_i = 0; _i < 2; _i++)
        {
            _s = _boats[_i];
            _s.x = boat_x; _s.y = boat_y; _s.angle = boat_turn + tilt; _s.xscale = 0.86; _s.yscale = 0.86;
            skelplayer_update(_s, _dt);
        }
        // Kip stands on the deck
        var _deck = skelplayer_bone_get_position(hull, "deck");
        hero.x = _deck[0]; hero.y = _deck[1]; hero.angle = (boat_turn + tilt) * 0.55; hero.xscale = aim[0] < hero.x ? -0.60 : 0.60; hero.yscale = 0.60;
        skelplayer_bone_set_position(hero, "aim", aim[0], aim[1]);
        skelplayer_update(hero, _dt);
        // the kraken looks at the boat, and its arms give way where they were hit
        var _to = [skelplayer_bone_get_position(monster, "eye_l"), skelplayer_bone_get_position(monster, "eye_r")], _eyes = ["look_l", "look_r"];
        for (_i = 0; _i < 2; _i++)
        {
            _k = point_direction(_to[_i][0], _to[_i][1], look[0], look[1]);
            skelplayer_bone_set_position(monster, _eyes[_i], _to[_i][0] + lengthdir_x(15, _k), _to[_i][1] + lengthdir_y(12, _k) - 2);
        }
        blink -= _dt;
        if (blink < 0 && state == "calm") { blink = 2.2 + random(2.4); skelplayer_play_once(monster, "blink", 3, 0); }
        for (_i = 0; _i < array_length(bends); _i++)
        {
            _s = bends[_i];
            if (abs(_s[0]) + abs(_s[1]) < 0.05) continue;
            _s[1] += (-_s[0] * 90 - _s[1] * 7) * _dt;
            _s[0] += _s[1] * _dt;
            for (_j = 3; _j < 9; _j++) skelplayer_bone_adjust(monster, arms[_i] + "_" + string(_j), -_s[0] * 0.55);
        }
        skelplayer_update(monster, _dt);
        if (state == "rise" && clock > 4) { state = "calm"; clock = 0; }
        // water runs off while it rises and sinks
        if ((state == "rise" && clock > 0.3 && clock < 3.4) || (state == "sink" && clock < 2.2)) repeat (3)
        {
            _k = 770 + random_range(-420, 420);
            array_push(drops, [_k, KR_SEA + 4, random_range(-60, 60), random_range(-300, -90), random_range(1.2, 3.4), random_range(0.5, 1.0), 0]);
            if (random(1) < 0.10) splash(_k, KR_SEA + 4, 0.22);
        }
        if (new_skin >= 0)
        {
            cut += _dt * 1250;
            if (cut > 1400) { skin = new_skin; new_skin = -1; skelplayer_set_skin(monster, skins[skin]); }
        }
        // shots
        for (_i = array_length(shots) - 1; _i >= 0; _i--)
        {
            _s = shots[_i];
            var _gone = _s[0] < -40 || _s[0] > 1320 || _s[1] < -60 || _s[1] > KR_SEA + 30;
            repeat (3)
            {
                if (_gone) break;
                _s[0] += _s[2] * _dt / 3;
                _s[1] += _s[3] * _dt / 3;
                if (_s[1] < KR_SEA && _s[0] > 380)
                {
                    _k = skelplayer_hit_point(monster, _s[0], _s[1]);
                    if (_k == "") for (_j = 3; _j < array_length(arms) && _k == ""; _j++) if (skelplayer_point_in_slot(monster, arms[_j], _s[0], _s[1])) _k = arms[_j];
                    if (_k != "") { hit(_s[0], _s[1], _k); _gone = true; }
                }
            }
            if (_gone) array_delete(shots, _i, 1);
        }
        for (_i = array_length(drops) - 1; _i >= 0; _i--)
        {
            _s = drops[_i];
            _s[0] += _s[2] * _dt;
            _s[1] += _s[3] * _dt;
            _s[3] += (_s[6] == 2 ? 260 : 620) * _dt;
            _s[5] -= _dt;
            if (_s[5] <= 0 || (_s[6] != 2 && _s[1] > (_s[6] ? KR_NEAR : KR_SEA) + 14)) array_delete(drops, _i, 1);
        }
        see = clamp(see + (bone_view ? _dt : -_dt) * 1.4, 0, 1);
    };

    // ---- drawing

    static quad = function(_x0, _y0, _x1, _y1, _u1 = 1, _v1 = 1)
    {
        draw_primitive_begin(pr_trianglestrip);
        draw_vertex_texture(_x0, _y0, 0, 0);
        draw_vertex_texture(_x1, _y0, _u1, 0);
        draw_vertex_texture(_x0, _y1, 0, _v1);
        draw_vertex_texture(_x1, _y1, _u1, _v1);
        draw_primitive_end();
    };

    static lit_begin = function(_lean, _haze, _glow, _keep = 0)
    {
        shader_set(shd_demo_lit);
        var _lamp = skelplayer_bone_get_position(hull, "lamp", 34);
        if (_lean != -1) texture_set_stage(p_lit.lean, sprite_get_texture(_lean, 0));
        shader_set_uniform_f(p_lit.set, _lean == -1 ? 0 : 1, see, _haze, _glow);
        shader_set_uniform_f(p_lit.lamp, _lamp[0], _lamp[1], 150, 1.25 + 0.14 * sin(time * 9) + 0.08 * sin(time * 23));
        shader_set_uniform_f(p_lit.flash, flash[0], flash[1], 170, flash[2]);
        shader_set_uniform_f_array(p_lit.flash_tint, flash_tint);
        shader_set_uniform_f(p_lit.cut, cut, _keep, 0, time);
        shader_set_uniform_f(p_lit.sweep, sweep[0], sweep[1], 0, 0);
    };

    static sea = function(_line, _size, _near, _bottom, _place)
    {
        // surface_copy draws through the world matrix, so the camera has to be off for it
        var _camera = matrix_get(matrix_world);
        matrix_set(matrix_world, matrix_build_identity());
        surface_copy(copy, 0, 0, scene);
        matrix_set(matrix_world, _camera);
        shader_set(shd_demo_sea);
        shader_set_uniform_f(p_sea.line, _line, _size, _near, time);
        shader_set_uniform_f(p_sea.view, cam[0], cam[1], cam[2], 0);
        shader_set_uniform_f(p_sea.size, view[0], view[1]);
        var _h = [];
        for (var _i = 0; _i < 4; _i++) array_push(_h, waves[_i][0], waves[_i][1], waves[_i][2], 0);
        shader_set_uniform_f_array(p_sea.hit, _h);
        var _deep = state == "under" ? clamp(clock * 0.9, 0, 1) : (state == "rise" ? 1 - clamp((clock - 2.4) / 1.4, 0, 0.72) : (state == "sink" ? clamp(0.28 + clock * 0.6, 0, 1) : 0.28));
        shader_set_uniform_f(p_sea.under, 770, 300, _deep * (0.8 + 0.2 * sin(time * 3)) * (_line == KR_SEA ? 0.62 : (_line == KR_NEAR ? 0.25 : 0)), 440);
        shader_set_uniform_f_array(p_sea.under_tint, lights[skin]);
        draw_primitive_begin_texture(pr_trianglestrip, surface_get_texture(copy));
        draw_vertex_texture(-300, _line - 60, 0, 0);
        draw_vertex_texture(1580, _line - 60, 1, 0);
        draw_vertex_texture(-300, _bottom, 0, 1);
        draw_vertex_texture(1580, _bottom, 1, 1);
        draw_primitive_end();
        shader_reset();
    };

    static draw_drops = function(_kind)
    {
        for (var _i = 0; _i < array_length(drops); _i++)
        {
            var _s = drops[_i];
            if (_s[6] != _kind) continue;
            if (_kind == 3)
            {
                var _m = 24 * clamp(_s[5], 0, 1);
                draw_circle_colour(_s[0], _s[1], _s[4] * (2 - _s[5] * 0.6), make_colour_rgb(_m * 0.7, _m * 0.95, _m), c_black, false);
                continue;
            }
            draw_set_alpha(min(1, _s[5] * 2.4) * 0.85);
            draw_set_colour(_kind == 2 ? make_colour_rgb(255, 200, 110) : make_colour_rgb(196, 232, 238));
            if (_s[4] > 3 && _kind != 2) draw_circle(_s[0], _s[1], _s[4] * 0.5, false);
            draw_line_width(_s[0], _s[1], _s[0] - _s[2] * 0.022, _s[1] - _s[3] * 0.022, _s[4]);
        }
        draw_set_alpha(1);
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

    static draw_monster = function()
    {
        var _glow = 1.05 + 0.35 * sin(time * 2.2) + 0.5 * shake;
        lit_begin(lean_kraken, 0.05, _glow, new_skin >= 0 ? 1 : 0);
        skelplayer_draw(monster);
        shader_reset();
        if (new_skin >= 0)
        {
            skelplayer_set_skin(monster, skins[new_skin]);
            lit_begin(lean_kraken, 0.05, _glow, -1);
            skelplayer_draw(monster);
            shader_reset();
            skelplayer_set_skin(monster, skins[skin]);
        }
    };

    static surfaces = function(_w, _h)
    {
        var _q = [[scene, _w, _h], [copy, _w, _h], [soft, _w div 4, _h div 4], [soft2, _w div 4, _h div 4]];
        for (var _i = 0; _i < 4; _i++)
        {
            var _s = _q[_i][0];
            if (surface_exists(_s) && (surface_get_width(_s) != _q[_i][1] || surface_get_height(_s) != _q[_i][2])) surface_free(_s);
            if (!surface_exists(_s)) _s = surface_create(max(1, _q[_i][1]), max(1, _q[_i][2]));
            _q[_i][0] = _s;
        }
        scene = _q[0][0]; copy = _q[1][0]; soft = _q[2][0]; soft2 = _q[3][0];
    };

    /// Draws the scene on _w by _h units of the GUI, with _k points for each.
    static draw = function(_w, _h, _k)
    {
        var _pw = max(16, round(_w * _k)), _ph = max(16, round(_h * _k)), _i, _s;
        view = [_w / _h * 720, 720];
        surfaces(_pw, _ph);
        var _z = cam[2] * _ph / 720, _old = matrix_get(matrix_world), _jx = shake * 9 * sin(time * 61), _jy = shake * 8 * sin(time * 47);
        var _m = matrix_build(_pw / 2 - (cam[0] + _jx) * _z, _ph / 2 - (cam[1] + _jy) * _z, 0, 0, 0, 0, _z, _z, 1);
        var _filter = gpu_get_texfilter();
        gpu_set_texfilter(true);
        surface_set_target(scene);
        draw_clear(c_black);
        matrix_set(matrix_world, _m);
        draw_set_colour(c_white);
        draw_set_alpha(1);
        gpu_set_blendenable(false);
        shader_set(shd_demo_sky);
        shader_set_uniform_f(p_sky.time, time);
        shader_set_uniform_f(p_sky.moon, 440, 142, 58, 0);
        quad(-300, -700, 1580, 460);
        shader_reset();
        gpu_set_blendenable(true);
        gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
        sea(432, 2, 0.06, KR_SEA + 60, 0);
        if (state != "under") draw_monster();
        if (see > 0) draw_bones(monster, KR_SEA + 10);
        gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
        draw_drops(0);
        gpu_set_blendmode(bm_add);
        draw_drops(3);
        gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
        sea(KR_SEA, 8, 0.38, KR_NEAR + 60, 0);
        // the boat, back to front
        lit_begin(lean_boat, 0, 0.9);
        skelplayer_draw(rig);
        shader_reset();
        lit_begin(-1, 0, 0);
        skelplayer_draw(hero);
        shader_reset();
        lit_begin(lean_boat, 0, 0.9);
        skelplayer_draw(hull);
        shader_reset();
        if (see > 0) { draw_bones(rig, 999); draw_bones(hero, 999); }
        gpu_set_blendmode(bm_add);
        var _lamp = skelplayer_bone_get_position(hull, "lamp", 32);
        draw_circle_colour(_lamp[0], _lamp[1], 80, make_colour_rgb(70, 40, 14), c_black, false);
        for (_i = 0; _i < array_length(shots); _i++)
        {
            _s = shots[_i];
            draw_circle_colour(_s[0], _s[1], 30, make_colour_rgb(190, 110, 40), c_black, false);
            draw_set_colour(make_colour_rgb(255, 230, 170));
            draw_line_width(_s[0], _s[1], _s[0] - _s[2] * 0.03, _s[1] - _s[3] * 0.03, 5);
        }
        if (flash[2] > 0.05) draw_circle_colour(flash[0], flash[1], 34 + 40 * flash[2], make_colour_rgb(min(255, 120 * flash[2]), min(255, 76 * flash[2]), min(255, 34 * flash[2])), c_black, false);
        draw_drops(2);
        gpu_set_blendmode(bm_normal);
        gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
        draw_drops(1);
        sea(KR_NEAR, 12, 1, 1500, 0);
        gpu_set_blendmode(bm_normal);
        matrix_set(matrix_world, _old);
        surface_reset_target();
        // the bright parts, blurred twice
        gpu_set_blendenable(false);
        for (_i = 0; _i < 4; _i++)
        {
            surface_set_target(_i mod 2 ? soft : soft2);
            shader_set(shd_demo_blur);
            var _r = _i < 2 ? 1.2 : 3.2, _sw = surface_get_width(soft), _sh = surface_get_height(soft);
            shader_set_uniform_f(p_blur.step, _i mod 2 ? 0 : _r / _sw, _i mod 2 ? _r / _sh : 0, _i == 0 ? 0.66 : 0);
            draw_surface_stretched(_i == 0 ? scene : (_i mod 2 ? soft2 : soft), 0, 0, _sw, _sh);
            shader_reset();
            surface_reset_target();
        }
        shader_set(shd_demo_post);
        texture_set_stage(p_post.soft, surface_get_texture(soft));
        var _cx = (770 - cam[0]) * cam[2] / view[0] + 0.5, _cy = (KR_SEA - 90 - cam[1]) * cam[2] / view[1] + 0.5;
        shader_set_uniform_f(p_post.ring, _cx, _cy, max(0, ring), ring > 0 ? max(0, 1 - ring / 1.5) : 0);
        shader_set_uniform_f(p_post.look, _w / _h, 0.40, 0.50, 1);
        draw_surface_stretched(scene, 0, 0, _w, _h);
        shader_reset();
        gpu_set_blendenable(true);
        gpu_set_texfilter(_filter);
    };

    /// Playing: the kraken comes up by itself, slams now and then, and leaves after 25 hits, to come back in another skin.
    static play = function(_dt, _mx, _my, _held)
    {
        if (state == "under" && clock > next) { skelplayer_set_skin(monster, skins[skin]); say("rise"); next = 7; }
        else if (state == "calm" && clock > next)
        {
            next = 4.5 + random(3);
            say(hits >= 25 ? "sink" : choose("roar", "slam_l", "slam_l", "slam_r"));
        }
        else if (state == "sink" && clock > 2.7) { state = "under"; clock = 0; next = 2.5; hits = 0; skin = (skin + 1) mod 3; }
        aim = [_mx, _my];
        look = [boat_x, boat_y - 60];
        if (_held) shoot();
        sweep = [-400, 1700];
        update(_dt);
    };

    static free = function()
    {
        var _q = [scene, copy, soft, soft2];
        for (var _i = 0; _i < 4; _i++) if (surface_exists(_q[_i])) surface_free(_q[_i]);
        if (sprite_exists(lean_kraken)) sprite_delete(lean_kraken);
        if (sprite_exists(lean_boat)) sprite_delete(lean_boat);
        skelplayer_free(sk_kraken);
        skelplayer_free(sk_boat);
    };
}

/// The page in the demo.
function demo_kraken(_dt)
{
    var _d = global.demo;
    if (_d.kraken == undefined) _d.kraken = new KrakenScene();
    var _s = _d.kraken;
    if (_s.problem != "") { demo_text(20, 90, _s.problem, c_red); return; }
    if (!_s.ready)
    {
        if (!skelplayer_is_ready(_s.sk_kraken) || !skelplayer_is_ready(_s.sk_boat) || sprite_get_width(_s.lean_kraken) < 2 || sprite_get_width(_s.lean_boat) < 2) return;
        _s.start();
    }
    var _wide = _d.w > _d.h, _u = _d.h / 720, _over = demo_on_button();
    _s.cam = _wide ? [640, 360, 1] : [570, 400, clamp(_d.w / _d.h * 720 / 780, 0.45, 1)];
    var _mx = (_d.mx - _d.w / 2) / _u / _s.cam[2] + _s.cam[0], _my = (_d.my - _d.h / 2) / _u / _s.cam[2] + _s.cam[1];
    _s.play(_dt, _mx, _my, _d.held && !_over && _d.my > 60);
    _s.draw(_d.w, _d.h, window_get_height() / _d.h);
    _d.buttons = [];
    var _bw = min(120, (_d.w - 30) / 4), _by = _d.h - 60, _ty = _wide ? _by + 22 : _by - 30;
    if (demo_button(12, _by, _bw, 46, "bones", _s.bone_view)) _s.bone_view = !_s.bone_view;
    if (demo_button(18 + _bw, _by, _bw, 46, "skin")) _s.change((_s.skin + 1) mod 3);
    if (demo_button(24 + _bw * 2, _by, _bw, 46, "roar") && _s.state == "calm") _s.say("roar");
    if (_s.see > 0) demo_text(_d.w - 14, _ty, string(_s.sk_kraken.bone_count) + " bones, " + string(_s.sk_kraken.physics_count) + " with physics", c_white, 1.25, fa_right);
    else demo_text(_d.w - 14, _ty, "Hold to shoot.  Hits: " + string(_s.hits), c_white, 1.25, fa_right);
}

/// Unattended: writes the film's pictures, or with `quick` one in 20.
function kraken_film_draw(_quick)
{
    static _s = undefined;
    static _f = 0;
    static _out = -1;
    if (_s == undefined) _s = new KrakenScene();
    if (_s.problem != "") { show_debug_message("ERROR in the film: " + _s.problem); game_end(); return; }
    if (!skelplayer_is_ready(global.demo.sk) || !skelplayer_is_ready(_s.sk_kraken) || !skelplayer_is_ready(_s.sk_boat)) return;
    if (_f >= 720) { game_end(); return; }
    repeat (_quick ? 10 : 1)
    {
        kraken_film(_s, _f / 30, 1 / 30);
        _f++;
    }
    var _h = _quick ? 720 : 1080, _w = _h * 16 / 9;
    if (!surface_exists(_out)) _out = surface_create(_w, _h);
    surface_set_target(_out);
    draw_clear(c_black);
    _s.draw(_w, _h, 1);
    surface_reset_target();
    surface_save(_out, "skelplayer_film" + string_replace_all(string_format(_f, 4, 0), " ", "0") + ".png");
    draw_surface_stretched(_out, 0, 0, display_get_gui_width(), display_get_gui_height());
}

/// The film: 24 seconds in steps of 1/30. It ends as it begins, with the sea alone.
function kraken_film(_s, _t, _dt)
{
    var _now = function(_t, _a) { return _t >= _a - 1 / 60 && _t < _a + 1 / 60; }, _i;
    var _ease = function(_a, _b, _t) { var _k = clamp((_t - _a) / (_b - _a), 0, 1); return _k * _k * (3 - 2 * _k); };
    if (_now(_t, 0)) { random_set_seed(7); _s.start(); repeat (90) _s.update(1 / 30); _s.time = 0; _s.state = "under"; _s.clock = 0.5; }
    if (_now(_t, 1.0)) _s.say("rise");
    if (_now(_t, 5.4)) _s.say("roar");
    var _shots = [[8.1, 760, 250], [8.45, 930, 330], [8.8, 640, 300], [9.15, 770, 180], [9.5, 520, 330], [9.85, 800, 260], [10.2, 700, 210], [12.7, 760, 230], [13.0, 860, 200]];
    for (_i = 0; _i < array_length(_shots); _i++)
    {
        if (_now(_t, _shots[_i][0])) _s.shoot();
        if (_t < _shots[_i][0] + 0.12) { _s.aim[0] += (_shots[_i][1] - _s.aim[0]) * 0.35; _s.aim[1] += (_shots[_i][2] - _s.aim[1]) * 0.35; break; }
    }
    if (_now(_t, 10.5)) _s.say("slam_l");
    if (_now(_t, 11.45)) skelplayer_machine_fire(_s.hero, "jump");
    if (_now(_t, 15.4)) _s.say("roar");
    _s.bone_view = _t > 13.6 && _t < 18.4;
    _s.sweep = [-400 + 2000 * _ease(17.3, 18.4, _t), -400 + 2100 * _ease(13.7, 14.9, _t)];
    if (_now(_t, 18.3)) _s.change(1);
    if (_now(_t, 19.7)) _s.change(2);
    if (_now(_t, 21.0)) _s.say("sink");
    if (_t > 23.6 && _s.state == "sink") { _s.state = "under"; _s.clock = 0; }
    _s.look = [_s.boat_x, _s.boat_y - 60];
    // the camera: place and size at some moments, with soft moves between
    var _c = [[0, 430, 470, 1.45], [1.6, 470, 455, 1.36], [4.6, 640, 366, 1.0], [7.6, 640, 366, 1.0], [8.8, 560, 372, 1.10], [10.6, 540, 380, 1.10], [11.6, 520, 372, 1.04], [13.6, 640, 362, 1.0], [17.6, 650, 360, 1.0], [18.8, 740, 316, 1.26], [21.0, 740, 320, 1.26], [23.4, 430, 470, 1.45], [24.1, 430, 470, 1.45]];
    for (_i = 0; _i < array_length(_c) - 2 && _t > _c[_i + 1][0]; _i++) {}
    var _k = _ease(_c[_i][0], _c[_i + 1][0], _t);
    _s.cam = [lerp(_c[_i][1], _c[_i + 1][1], _k), lerp(_c[_i][2], _c[_i + 1][2], _k), lerp(_c[_i][3], _c[_i + 1][3], _k)];
    _s.update(_dt);
}
