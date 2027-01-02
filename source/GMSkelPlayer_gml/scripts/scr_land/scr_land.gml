// Two pages on dry land: the walker, whose six legs find the ground by IK, and the meadow, where a state machine drives Kip.
// Sky and ground are shaders; the walker, Kip and the balloons' riders are characters of GMSkelPlayer.

function LandStage() : DemoStage() constructor
{
    p_day = uniform(shd_demo_day, ["time", "cam", "sun", "pal"]);
    p_land = uniform(shd_demo_land, ["line", "rocks", "dark", "light", "soil"]);
    style = 0; horizon = 40; sun = [330, -34, 46, 1];
    level = 600; hills = 1; grass = 0; rock_gap = 210; rock_tall = 1;
    pal = [0.17, 0.20, 0.46, 0.76, 0.40, 0.52, 1.0, 0.72, 0.44, 1.0, 0.62, 0.30, 0.60, 0.33, 0.44, 0.34, 0.15, 0.22, 0.42, 0.25, 0.44];
    soil = [0.88, 0.52, 0.31, 0.62, 0.30, 0.22, 0.22, 0.09, 0.14, 1.0, 0.80, 0.54];
    light = { sun: [0.66, -0.52, 0.50, 1.05], tint: [1.0, 0.76, 0.48], fill: [0.36, 0.30, 0.44], bounce: [0.34, 0.16, 0.08], haze: [0.90, 0.60, 0.45] };
    puffs = []; darks = []; near_dark = 0.90;
    dot = demo_soft_dot();

    /// The rock number _k: [x, half width, height, a number].
    static rock = function(_k)
    {
        var _h = demo_hash(_k + 0.5);
        return [(_k + 0.5) * rock_gap + (demo_hash(_k) - 0.5) * rock_gap * 0.5, 34 + 44 * demo_hash(_k + 0.25), _h < 0.2 ? 0 : (24 + 84 * _h) * rock_tall, _h];
    };

    /// The height of the ground at _x. shd_demo_land has the same sum.
    static ground = function(_x)
    {
        var _b = level - (40 * sin(_x * 0.0031) + 24 * sin(_x * 0.0083 + 1) + 9 * sin(_x * 0.021 + 2)) * hills, _y = _b, _n = floor(_x / rock_gap);
        for (var _k = _n - 1; _k <= _n + 1; _k++)
        {
            var _r = rock(_k), _d = abs(_x - _r[0]) / _r[1];
            if (_d < 1 && _r[2] > 0) _y = min(_y, _b - _r[2] * power(1 - _d * _d * _d, 0.55));
        }
        return _y;
    };

    static draw_sky = function()
    {
        var _s = seen();
        gpu_set_blendenable(false);
        shader_set(shd_demo_day);
        shader_set_uniform_f(p_day.time, time);
        shader_set_uniform_f(p_day.cam, cam[0], cam[1], style, horizon);
        shader_set_uniform_f_array(p_day.sun, sun);
        shader_set_uniform_f_array(p_day.pal, pal);
        quad(_s[0], _s[1], _s[2], _s[3]);
        shader_reset();
        gpu_set_blendenable(true);
    };

    /// The ground, or with _near a dark shape close to the camera that passes faster.
    static draw_land = function(_near = false)
    {
        var _s = seen(), _shift = _near ? cam[0] * 0.55 : 0, _n = floor((cam[0] + _shift) / rock_gap), _list = [], _i;
        for (_i = -6; _i < 6; _i++) { var _r = rock(_n + _i); array_push(_list, _r[0], _r[1], _near ? 0 : _r[2], _r[3]); }
        shader_set(shd_demo_land);
        shader_set_uniform_f(p_land.line, _near ? cam[1] + 322 / cam[2] : level, _near ? 0.45 : hills, grass * (_near ? 2.4 : 1), time);
        shader_set_uniform_f_array(p_land.rocks, _list);
        _list = array_create(40, 0);
        for (_i = 0; _i < 10; _i++)
        {
            var _has = !_near && _i < array_length(darks);
            _list[_i * 4] = _has ? darks[_i][0] : 0;
            _list[_i * 4 + 1] = _has ? darks[_i][1] : 0;
            _list[_i * 4 + 2] = _has ? darks[_i][2] : 1;
            _list[_i * 4 + 3] = _has ? darks[_i][3] : 0;
        }
        shader_set_uniform_f_array(p_land.dark, _list);
        shader_set_uniform_f(p_land.light, light.sun[0], light.sun[1], _near ? near_dark : 0, _shift);
        shader_set_uniform_f_array(p_land.soil, soil);
        quad(_s[0], _near ? _s[3] - 190 / cam[2] : min(level - 260 * max(0.5, hills), _s[3]), _s[2], _s[3]);
        shader_reset();
    };

    static puff = function(_x, _y, _vx, _vy, _r, _life, _colour, _alpha) { array_push(puffs, [_x, _y, _vx, _vy, _r, _life, _life, _colour, _alpha]); };

    static move_puffs = function(_dt)
    {
        for (var _i = array_length(puffs) - 1; _i >= 0; _i--)
        {
            var _p = puffs[_i];
            _p[0] += _p[2] * _dt;
            _p[1] += _p[3] * _dt;
            _p[2] *= exp(-_dt * 1.6);
            _p[3] *= exp(-_dt * 1.2);
            _p[5] -= _dt;
            if (_p[5] <= 0) array_delete(puffs, _i, 1);
        }
    };

    static draw_puffs = function()
    {
        for (var _i = 0; _i < array_length(puffs); _i++)
        {
            var _p = puffs[_i], _k = 1 - _p[5] / _p[6], _r = _p[4] * (0.45 + 1.1 * sqrt(_k)) / 32;
            draw_sprite_ext(dot, 0, _p[0], _p[1], _r, _r, 0, _p[7], _p[8] * (1 - _k) * min(1, _k * 9));
        }
    };

    static free_land = function()
    {
        free_surfaces();
        if (sprite_exists(dot)) sprite_delete(dot);
    };
}

/// A round dot of 64 points that fades out.
function demo_soft_dot()
{
    var _s = surface_create(64, 64);
    surface_set_target(_s);
    draw_clear_alpha(c_white, 0);
    gpu_set_blendmode_ext(bm_one, bm_zero);
    for (var _i = 31; _i > 0; _i--)
    {
        var _k = 1 - _i / 31;
        draw_set_alpha(_k * _k * (3 - 2 * _k));
        draw_circle_colour(32, 32, _i, c_white, c_white, false);
    }
    gpu_set_blendmode(bm_normal);
    draw_set_alpha(1);
    surface_reset_target();
    var _r = sprite_create_from_surface(_s, 0, 0, 64, 64, false, false, 32, 32);
    surface_free(_s);
    return _r;
}

// ---- the walker ---------------------------------------------------------------------------------------------

function WalkerScene() : LandStage() constructor
{
    sk = skelplayer_load("walker.json");
    problem = sk == undefined ? skelplayer_get_error() : "";
    lean = sprite_add("walker_n.png", 1, false, false, 0, 0);
    ready = false;
    static CYCLE = 300;
    static SWING = 0.36;

    static is_ready = function() { return skelplayer_is_ready(sk) && sprite_get_width(lean) > 2; };

    static start = function()
    {
        place = 0; walk = 0; pace = 0; want = 150; shake = 0; smoke = 0; blink = 1.5; height = ground(0); turn = 0; bone_view = false;
        machine = skelplayer_create(sk, 0, height);
        skelplayer_play(machine, "idle");
        rider = skelplayer_create(global.demo.big, 0, 0, ["outfit/explorer", "hat/explorer"]);
        skelplayer_machine_start(rider, "hero");
        rider.xscale = 0.58; rider.yscale = 0.58;
        // name, place under the hull, when in the round it steps, then: planted at x, y, from x, y, lift, in the air, angle
        legs = [["near_r", -214, 0.00], ["near_m", -36, 0.50], ["near_f", 178, 0.02], ["far_r", -150, 0.52], ["far_m", 40, 0.04], ["far_f", 226, 0.48]];
        for (var _i = 0; _i < 6; _i++)
        {
            var _l = legs[_i], _x = best(_l[1] + (_l[2] < 0.3 ? 0 : 50));
            array_push(_l, _x, ground(_x), _x, ground(_x), 0, false, 0, _x, ground(_x));
        }
        puffs = [];
        ready = true;
    };

    /// Near _x, the place where a foot stands best: high and flat.
    static best = function(_x)
    {
        var _b = _x, _v = 1000000;
        for (var _d = -42; _d <= 42; _d += 14)
        {
            var _k = ground(_x + _d) + 1.1 * abs(ground(_x + _d - 16) - ground(_x + _d + 16)) + abs(_d) * 0.2;
            if (_k < _v) { _v = _k; _b = _x + _d; }
        }
        return _b;
    };

    static update = function(_dt)
    {
        var _i, _sum = 0, _tilt = 0;
        time += _dt;
        pace += (want - pace) * (1 - exp(-_dt * 1.8));
        place += pace * _dt;
        walk += pace * _dt / CYCLE;
        shake *= exp(-_dt * 7);
        move_puffs(_dt);
        darks = [];
        for (_i = 0; _i < 6; _i++)
        {
            var _l = legs[_i], _p = walk + _l[2], _u;
            _p -= floor(_p);
            if (pace < 0) _p = 1 - _p;
            _u = _p / SWING;
            if (_u < 1 && abs(pace) > 4)
            {
                if (!_l[8])
                {
                    _l[8] = true;
                    _l[5] = _l[10]; _l[6] = _l[11];
                    _l[3] = best(place + _l[1] + sign(pace) * CYCLE * ((1 - _u) * SWING + (1 - SWING) / 2));
                    _l[4] = ground(_l[3]);
                    var _top = min(_l[4], _l[6]);
                    _l[7] = 46;
                    for (var _j = 1; _j < 8; _j++) _l[7] = max(_l[7], _top - ground(lerp(_l[5], _l[3], _j / 8)) + 30);
                    _l[7] = min(_l[7], 130);
                }
                var _e = _u * _u * (3 - 2 * _u);
                _l[10] = lerp(_l[5], _l[3], _e);
                _l[11] = lerp(_l[6], _l[4], _e) - _l[7] * sin(pi * power(_u, 0.85));
                _l[9] = -16 * sin(pi * _u) * sign(pace);
            }
            else
            {
                if (_l[8])
                {
                    _l[8] = false;
                    shake = max(shake, 0.55);
                    repeat (9) puff(_l[3] + random_range(-44, 44), _l[4] - random(5), random_range(-120, 120), random_range(-64, -8), random_range(12, 30), random_range(0.6, 1.3), make_colour_rgb(238, 176, 126), 0.45);
                }
                _l[10] = _l[3];
                _l[11] = _l[4];
                _l[9] = clamp(point_direction(_l[3] - 18, ground(_l[3] - 18), _l[3] + 18, ground(_l[3] + 18)), 0, 360);
                if (_l[9] > 180) _l[9] -= 360;
                _l[9] = clamp(_l[9], -24, 24);
            }
            _sum += _l[4] / 6;
            _tilt += (_l[1] - 7) * _l[4] / 160000;
            var _away = ground(_l[10]) - _l[11];
            array_push(darks, [_l[10], ground(_l[10]) + 5, 62 + _away * 0.3, 0.55 * exp(-_away / 60)]);
        }
        height += (_sum - height) * (1 - exp(-_dt * 2.6));
        turn += (-radtodeg(arctan(_tilt)) * 0.62 - turn) * (1 - exp(-_dt * 2.4));
        machine.x = place;
        machine.y = height + 6 * sin(walk * pi * 4) + 2 * shake;
        machine.angle = turn + 0.9 * sin(walk * pi * 2);
        for (_i = 0; _i < 6; _i++)
        {
            var _l = legs[_i];
            skelplayer_bone_set_position(machine, _l[0] + "_foot", _l[10], _l[11] - 32); // the ankle is 38 above the tips of the sole; 32, since the sole is arched and the rocks are round
            skelplayer_bone_set_angle(machine, _l[0] + "_foot", _l[9]);
        }
        blink -= _dt;
        if (blink < 0) { blink = 2 + random(2); skelplayer_play_once(machine, "blink", 1, 0); }
        skelplayer_update(machine, _dt);
        var _deck = skelplayer_bone_get_position(machine, "deck", 8, 3);
        rider.x = _deck[0]; rider.y = _deck[1]; rider.angle = machine.angle * 0.7;
        skelplayer_update(rider, _dt);
        smoke -= _dt;
        if (smoke < 0)
        {
            smoke = 0.085;
            var _c = skelplayer_bone_get_position(machine, "body", -116, 186);
            puff(_c[0], _c[1], random_range(-34, -12), random_range(-96, -62), random_range(20, 32), random_range(1.5, 2.4), make_colour_rgb(96, 74, 96), 0.50);
        }
        see = clamp(see + (bone_view ? _dt : -_dt) * 2.2, 0, 1);
    };

    static draw = function(_w, _h, _k)
    {
        open(_w, _h, _k, shake * 1.6 * sin(time * 71), shake * 3.2 * sin(time * 53));
        draw_sky();
        draw_land();
        draw_puffs();
        var _lamp = skelplayer_bone_get_position(machine, "head", 34, -6);
        lit(lean, 0, 1.15);
        skelplayer_draw(machine);
        shader_reset();
        lit(-1);
        skelplayer_draw(rider);
        shader_reset();
        gpu_set_blendmode(bm_add);
        draw_sprite_ext(dot, 0, _lamp[0], _lamp[1], 4.2, 4.2, 0, make_colour_rgb(255, 176, 80), 0.34 * (1 - see));
        if (see > 0)
        {
            draw_bones(machine, 100000);
            gpu_set_blendmode(bm_add);
            draw_set_colour(make_colour_rgb(255, 190, 70));
            for (var _i = 0; _i < 6; _i++)
            {
                var _l = legs[_i];
                draw_set_alpha(see);
                draw_circle(_l[10], _l[11] - 40, 9, false);
                draw_set_alpha(see * 0.9);
                for (var _j = 0; _j < 3; _j++) draw_circle(_l[10], _l[11] - 40, 17 + _j * 0.7, true);
            }
            draw_set_alpha(1);
            draw_set_colour(c_white);
        }
        blend_over();
        draw_land(true);
        close(_w, _h);
    };

    static free = function()
    {
        free_land();
        if (sprite_exists(lean)) sprite_delete(lean);
        skelplayer_free(sk);
    };
}

function demo_walker(_dt)
{
    var _d = global.demo;
    if (_d.walker == undefined) _d.walker = new WalkerScene();
    var _s = _d.walker;
    if (_s.problem != "") { demo_text(20, 90, _s.problem, c_red); return; }
    if (!_s.ready) { if (!_s.is_ready()) return; _s.start(); }
    var _wide = _d.w > _d.h, _by = _d.h - 60, _bw = min(120, (_d.w - 36) / 4), _go = 0;
    if (keyboard_check(ord("A")) || keyboard_check(vk_left)) _go = -1;
    if (keyboard_check(ord("D")) || keyboard_check(vk_right)) _go = 1;
    if (_d.held && point_in_rectangle(_d.mx, _d.my, 12, _by, 12 + _bw, _by + 46)) _go = -1;
    if (_d.held && point_in_rectangle(_d.mx, _d.my, 18 + _bw, _by, 18 + _bw * 2, _by + 46)) _go = 1;
    if (_go != 0) _d.walked = true;
    _s.want = _d.walked ? _go * 210 : 150;            // it walks by itself until somebody steers
    _s.update(_dt);
    _s.cam = [_s.place + 20, _s.height - 226, _wide ? 0.86 : 0.58];
    _s.draw(_d.w, _d.h, window_get_height() / _d.h * demo_sharp());
    _d.buttons = [];
    demo_button(12, _by, _bw, 46, "<");
    demo_button(18 + _bw, _by, _bw, 46, ">");
    if (demo_button(24 + _bw * 2, _by, _bw, 46, "bones", _s.bone_view) || keyboard_check_pressed(ord("B"))) _s.bone_view = !_s.bone_view;
    if (demo_button(30 + _bw * 3, _by, _bw, 46, "wave")) skelplayer_machine_fire(_s.rider, "wave");
    if (_wide) demo_text(_d.w - 14, _by + 22, "Six legs with IK. A and D walk.", c_white, 1.25, fa_right);
}

// ---- the meadow: a state machine, aiming, shots and hit areas ----------------------------------------------------------

function MeadowScene() : LandStage() constructor
{
    style = 1; horizon = 96; sun = [-430, -250, 40, 0.42]; grass = 1; near_dark = 0.42; hills = 0.72; rock_gap = 520; rock_tall = 0; level = 560;
    pal = [0.16, 0.44, 0.84, 0.42, 0.74, 0.95, 1.0, 0.93, 0.78, 1.0, 0.86, 0.56, 0.50, 0.74, 0.76, 0.20, 0.52, 0.32, 0.64, 0.76, 0.92];
    soil = [0.42, 0.74, 0.20, 0.54, 0.36, 0.21, 0.25, 0.15, 0.12, 1.0, 0.94, 0.72];
    light = { sun: [-0.50, -0.62, 0.60, 0.62], tint: [1.0, 0.92, 0.74], fill: [0.66, 0.70, 0.78], bounce: [0.16, 0.24, 0.08], haze: [0.8, 0.9, 0.9] };
    bleed = [0.80, 0.26, 0.28];
    problem = ""; ready = false;
    balloon = demo_big_balloon();
    static wear = ["explorer", "knight", "pajama"];
    static hues = [[238, 74, 92], [255, 178, 50], [70, 170, 240], [160, 104, 230], [60, 196, 150], [255, 120, 180]];

    static is_ready = function() { return skelplayer_is_ready(global.demo.big); };

    static start = function()
    {
        hero = skelplayer_create(global.demo.big, 0, 0, ["outfit/explorer", "hat/explorer"]);
        skelplayer_machine_start(hero, "hero");
        skelplayer_on(hero, "event", method(self, function(_ch, _e) { heard(_e); }));
        place = 0; pace = 0; clothes = 0; facing = 1; hits = 0; wait = 0; aim = [400, 300]; aiming = false; angle = 0; air = 0; far = 420;
        shots = []; bits = []; balloons = []; riders = []; hats = []; puffs = []; flash = 0; change = 0;
        ready = true;
    };

    static heard = function(_e)
    {
        switch (_e.name)
        {
            case "step":
                if (global.demo.sound_on) audio_play_sound(snd_step, 0, false, _e.volume);
                if (abs(pace) > 200) repeat (3) puff(place - facing * 18 + random_range(-10, 10), ground(place) - 4, -pace * 0.10 + random_range(-30, 30), random_range(-50, -12), random_range(7, 14), random_range(0.35, 0.6), make_colour_rgb(236, 226, 190), 0.5);
                break;
            case "jump": if (global.demo.sound_on) audio_play_sound(snd_jump, 0, false, 0.5); break;
            case "land": repeat (12) puff(place + random_range(-34, 34), ground(place) - 4, random_range(-130, 130), random_range(-50, -8), random_range(9, 20), random_range(0.4, 0.8), make_colour_rgb(236, 226, 190), 0.55); break;
            case "shoot":
                if (global.demo.sound_on) audio_play_sound(snd_shot, 0, false, 0.4);
                var _p = skelplayer_bone_get_position(hero, "muzzle"), _a = point_direction(_p[0], _p[1], aim[0], aim[1]);
                array_push(shots, [_p[0], _p[1], lengthdir_x(1500, _a), lengthdir_y(1500, _a), 1.2]);
                flash = 1;
                break;
        }
    };

    static shoot = function() { if (wait <= 0) { wait = 0.2; skelplayer_machine_fire(hero, "shoot"); } };

    static dress = function(_n)
    {
        clothes = _n;
        skelplayer_set_skin(hero, ["outfit/" + wear[_n], "hat/" + wear[_n]]);
        change = 1;
        repeat (34)
        {
            var _a = random(360), _v = random_range(60, 420);
            array_push(bits, [place + random_range(-20, 20), hero.y - random_range(20, 190), lengthdir_x(_v, _a) + pace * 0.7, lengthdir_y(_v, _a), random_range(3, 7), random_range(0.5, 1.0), random(360), make_colour_rgb(255, 222, 120), false]);
        }
    };

    static burst = function(_b)
    {
        hits++;
        if (global.demo.sound_on) audio_play_sound(snd_hit, 0, false, 0.5);
        repeat (26)
        {
            var _a = random(360), _v = random_range(80, 520);
            array_push(bits, [_b[0], _b[1] - 40, lengthdir_x(_v, _a), lengthdir_y(_v, _a), random_range(4, 11), random_range(0.5, 1.1), random(360), _b[3], true]);
        }
    };

    static update = function(_dt, _move)
    {
        var _i, _j, _s, _y;
        time += _dt; wait -= _dt;
        flash *= exp(-_dt * 16);
        change *= exp(-_dt * 5);
        pace += clamp(_move * 330 - pace, -900 * _dt, 760 * _dt);
        place += pace * _dt;
        skelplayer_machine_set(hero, "speed", abs(pace) / 165);
        skelplayer_machine_set(hero, "aim", aiming);
        _y = ground(place);
        var _lean = point_direction(place - 30, ground(place - 30), place + 30, ground(place + 30));
        if (_lean > 180) _lean -= 360;
        angle += (_lean * 0.5 - angle) * (1 - exp(-_dt * 12));
        if (aiming) facing = aim[0] < place ? -1 : 1;
        else if (abs(pace) > 20) facing = sign(pace);
        hero.x = place; hero.y = _y + 3; hero.angle = angle; hero.xscale = facing; hero.yscale = 1;
        skelplayer_bone_set_position(hero, "aim", aim[0], aim[1]);
        skelplayer_update(hero, _dt);
        move_puffs(_dt);
        var _hip = skelplayer_bone_get_position(hero, "hip"), _up = _y - _hip[1];
        darks = [[place, _y + 7, 58, 0.55 * clamp(1.6 - _up / 160, 0.15, 1)]];
        // balloons rise and sway; a shot bursts them
        for (_i = array_length(balloons) - 1; _i >= 0; _i--)
        {
            _s = balloons[_i];
            _s[1] += _s[4] * _dt;
            _s[5] += _dt;
            if (_s[1] < _y - 900) array_delete(balloons, _i, 1);
        }
        for (_i = array_length(hats) - 1; _i >= 0; _i--) if (abs(hats[_i][0] - place) < 46) { dress(hats[_i][1]); array_delete(hats, _i, 1); }
        for (_i = 0; _i < array_length(riders); _i++)
        {
            _s = riders[_i];
            _s.y = ground(_s.x) + 3;
            _s.xscale = _s.x > place ? -1 : 1;
            skelplayer_update(_s, _dt);
        }
        for (_i = array_length(shots) - 1; _i >= 0; _i--)
        {
            _s = shots[_i];
            var _x0 = _s[0], _y0 = _s[1], _gone = false;
            _s[0] += _s[2] * _dt; _s[1] += _s[3] * _dt; _s[4] -= _dt;
            for (_j = array_length(balloons) - 1; _j >= 0 && !_gone; _j--)
            {
                var _b = balloons[_j], _bx = _b[0] + 9 * sin(_b[5] * 1.6), _k = clamp(((_bx - _x0) * _s[2] + (_b[1] - 44 - _y0) * _s[3]) / (_s[2] * _s[2] + _s[3] * _s[3]), 0, _dt);
                if (point_distance(_x0 + _s[2] * _k, _y0 + _s[3] * _k, _bx, _b[1] - 44) < 48) { burst(_b); array_delete(balloons, _j, 1); _gone = true; }
            }
            for (_j = 0; _j < array_length(riders) && !_gone; _j++) if (skelplayer_hit_line(riders[_j], _x0, _y0, _s[0], _s[1]) != "") { skelplayer_play_once(riders[_j], "hurt", 2); hits++; _gone = true; }
            if (_gone || _s[4] < 0 || _s[1] > ground(_s[0])) array_delete(shots, _i, 1);
        }
        for (_i = array_length(bits) - 1; _i >= 0; _i--)
        {
            _s = bits[_i];
            _s[0] += _s[2] * _dt; _s[1] += _s[3] * _dt;
            _s[2] *= exp(-_dt * 2.2); _s[3] = _s[3] * exp(-_dt * 2.2) + 420 * _dt;
            _s[5] -= _dt; _s[6] += 420 * _dt;
            if (_s[5] < 0) array_delete(bits, _i, 1);
        }
    };

    static draw = function(_w, _h, _k)
    {
        var _i, _s;
        open(_w, _h, _k);
        draw_sky();
        for (_i = 0; _i < array_length(balloons); _i++)
        {
            _s = balloons[_i];
            draw_sprite_ext(balloon, 0, _s[0] + 9 * sin(_s[5] * 1.6), _s[1], 0.5, 0.5, 4 * sin(_s[5] * 1.6 + 1), _s[3], 1);
        }
        draw_land();
        draw_puffs();
        lit(-1);
        skelplayer_batch_begin();
        for (_i = 0; _i < array_length(riders); _i++) skelplayer_batch_add(riders[_i]);
        skelplayer_batch_end();
        shader_reset();
        skelplayer_draw(hero);
        for (_i = 0; _i < array_length(hats); _i++)
        {
            _s = hats[_i];
            var _img = global.demo.big.images[$ "k:hat/" + wear[_s[1]]], _hy = ground(_s[0]) - 210 + 12 * sin(time * 3);
            gpu_set_blendmode(bm_add);
            draw_sprite_ext(dot, 0, _s[0], _hy, 4.2, 4.2, 0, make_colour_rgb(255, 180, 60), 0.30);
            blend_over();
            hat_picture(_s[1], _s[0], _hy, 0.72, 10 * sin(time * 2));
        }
        gpu_set_blendmode(bm_add);
        for (_i = 0; _i < array_length(shots); _i++)
        {
            _s = shots[_i];
            draw_sprite_ext(dot, 0, _s[0], _s[1], 1.1, 1.1, 0, make_colour_rgb(255, 150, 60), 0.9);
            draw_set_colour(make_colour_rgb(255, 226, 150));
            draw_line_width(_s[0], _s[1], _s[0] - _s[2] * 0.03, _s[1] - _s[3] * 0.03, 7);
        }
        if (change > 0.02) draw_sprite_ext(dot, 0, place, hero.y - 110, 7 * (1.4 - change), 7 * (1.4 - change), 0, make_colour_rgb(255, 230, 150), change);
        blend_over();
        for (_i = 0; _i < array_length(bits); _i++)
        {
            _s = bits[_i];
            draw_set_colour(_s[7]);
            draw_set_alpha(min(1, _s[5] * 3));
            var _a = _s[6], _r = _s[4];
            draw_triangle(_s[0] + lengthdir_x(_r, _a), _s[1] + lengthdir_y(_r, _a), _s[0] + lengthdir_x(_r, _a + 130), _s[1] + lengthdir_y(_r, _a + 130), _s[0] + lengthdir_x(_r, _a + 230), _s[1] + lengthdir_y(_r, _a + 230), false);
        }
        draw_set_alpha(1);
        draw_set_colour(c_white);
        draw_land(true);
        close(_w, _h);
    };

    /// A hat alone, from the picture page of Kip.
    static hat_picture = function(_n, _x, _y, _size, _angle)
    {
        var _sk = global.demo.big, _p = _sk.images[$ "k:hat/" + wear[_n]];
        if (_p == undefined) _p = _sk.images[$ "hat/" + wear[_n]];
        if (_p == undefined) return;
        var _sp = _sk.pages[_p.page].sprite, _z = _size * 0.5, _c = dcos(_angle) * _z, _q = dsin(_angle) * _z;
        draw_sprite_general(_sp, 0, _p.x, _p.y, _p.w, _p.h, _x - _p.w / 2 * _c - _p.h / 2 * _q, _y + _p.w / 2 * _q - _p.h / 2 * _c, _z, _z, _angle, c_white, c_white, c_white, c_white, 1);
    };

    static add_balloon = function(_x, _y, _hue, _rise)
    {
        array_push(balloons, [_x, _y, 0, make_colour_rgb(hues[_hue][0], hues[_hue][1], hues[_hue][2]), _rise, random(6)]);
    };

    static add_friend = function(_x, _wear)
    {
        var _c = skelplayer_create(global.demo.big, _x, ground(_x), ["outfit/" + _wear, "hat/" + _wear]);
        skelplayer_machine_start(_c, "hero");
        skelplayer_update(_c, random(1));
        array_push(riders, _c);
        return _c;
    };

    static free = function()
    {
        free_land();
        if (sprite_exists(balloon)) sprite_delete(balloon);
    };
}

/// A balloon in white, to be drawn in any colour: 160 by 288, with its knot and string.
function demo_big_balloon()
{
    var _s = surface_create(160, 288), _i;
    surface_set_target(_s);
    draw_clear_alpha(c_white, 0);
    gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
    draw_set_alpha(1);
    draw_set_colour(make_colour_rgb(60, 50, 80));
    for (_i = 0; _i < 24; _i++) draw_line_width(80 + 6 * sin(_i * 0.4), 176 + _i * 4.6, 80 + 6 * sin((_i + 1) * 0.4), 180.6 + _i * 4.6, 3);
    draw_triangle(80, 160, 66, 184, 94, 184, false);
    draw_ellipse(8, 2, 152, 170, false);
    for (_i = 0; _i < 40; _i++)
    {
        var _k = _i / 39, _v = 168 + 87 * (1 - power(1 - _k, 2));
        draw_set_colour(make_colour_rgb(_v, _v, _v));
        draw_ellipse(lerp(14, 40, _k), lerp(8, 22, _k), lerp(146, 84, _k), lerp(164, 76, _k), false);
    }
    gpu_set_blendmode(bm_normal);
    surface_reset_target();
    var _r = sprite_create_from_surface(_s, 0, 0, 160, 288, false, true, 80, 176);
    surface_free(_s);
    return _r;
}

function demo_range(_dt)
{
    var _d = global.demo;
    if (_d.game == undefined) _d.game = new MeadowScene();
    var _s = _d.game, _i;
    if (!_s.ready)
    {
        if (!_s.is_ready()) return;
        _s.start();
        _s.aiming = true;
        _s.add_friend(900, "pajama");
        _s.add_friend(-700, "knight");
    }
    var _wide = _d.w > _d.h, _u = _d.h / 720, _move = 0, _by = _d.h - 84, _bw = min(96, (_d.w - 24) / 5), _over = demo_on_button();
    if (keyboard_check(ord("A")) || keyboard_check(vk_left)) _move = -1;
    if (keyboard_check(ord("D")) || keyboard_check(vk_right)) _move = 1;
    if (_d.held && point_in_rectangle(_d.mx, _d.my, 12, _by, 12 + _bw, _by + 70)) _move = -1;
    if (_d.held && point_in_rectangle(_d.mx, _d.my, 18 + _bw, _by, 18 + _bw * 2, _by + 70)) _move = 1;
    if (keyboard_check_pressed(vk_space)) skelplayer_machine_fire(_s.hero, "jump");
    _s.cam = [_s.place + (_wide ? 150 : 0), _s.ground(_s.place) * 0.4 + _s.level * 0.6 - 222, _wide ? 1 : 0.72];
    if (!_over) _s.aim = [(_d.mx - _d.w / 2) / _u / _s.cam[2] + _s.cam[0], (_d.my - _d.h / 2) / _u / _s.cam[2] + _s.cam[1]];
    if (_d.held && !_over && _d.my > 60) _s.shoot();
    if (array_length(_s.balloons) < 7 && random(1) < _dt * 1.6) _s.add_balloon(_s.cam[0] + random_range(-560, 760), _s.level + 90, irandom(5), random_range(-120, -60));
    _s.update(_dt, _move);
    _s.draw(_d.w, _d.h, window_get_height() / _d.h * demo_sharp());
    _d.buttons = [];
    demo_button(12, _by, _bw, 70, "<");
    demo_button(18 + _bw, _by, _bw, 70, ">");
    if (demo_button(_d.w - _bw - 12, _by, _bw, 70, "jump")) skelplayer_machine_fire(_s.hero, "jump");
    if (demo_button(_d.w - _bw * 2 - 18, _by, _bw, 70, "clothes")) _s.dress((_s.clothes + 1) mod 3);
    demo_text(12, 78, "Hold to shoot, A and D to walk, SPACE to jump.  Hits: " + string(_s.hits), DEMO_INK, min(1.25, (_d.w - 24) / 440));
    demo_text(12, 104, "State: " + skelplayer_machine_get_state(_s.hero, "body") + " / " + skelplayer_machine_get_state(_s.hero, "arm"), DEMO_INK, 1.1);
}
