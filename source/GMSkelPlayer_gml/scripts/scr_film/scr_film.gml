// Unattended: writes the pictures of a promo clip. SKELPLAYER_RUN=film-<clip>[-<one picture in N>[-<from second>[-<to second>]]]
// Each picture is a step of 1/60 second, whatever time it takes to draw, and is drawn at 3840 x 2160 and made smaller.

function film_draw(_mode)
{
    static _f = undefined;
    static _out = -1;
    static _wait = 0;
    if (_f == undefined)
    {
        var _p = string_split(_mode, "-"), _n = array_length(_p);
        random_set_seed(7);
        _f = { clip: _p[1], every: _n > 2 ? max(1, real(_p[2])) : 1, from: _n > 3 ? real(_p[3]) : 0, upto: _n > 4 ? real(_p[4]) : 1000, frame: 0, scene: undefined, started: false, count: 0 };
        switch (_f.clip)
        {
            case "walker": _f.scene = new WalkerScene(); break;
            case "jelly": _f.scene = new JellyScene(); break;
            case "meadow": _f.scene = new MeadowScene(); break;
            case "crowd": _f.scene = new BeachScene(); break;
            default: _f.scene = new KrakenScene();
        }
    }
    var _s = _f.scene, _end = { attack: 10, bones: 8, skins: 8, hits: 8, walker: 10, jelly: 10, meadow: 11, crowd: 9 };
    if (_s.problem != "") { show_debug_message("ERROR in the film: " + _s.problem); game_end(); return; }
    if (_wait++ < 10 || !skelplayer_is_ready(global.demo.big)) return;
    var _last = min(_f.upto, _end[$ _f.clip]) * 60;
    if (_f.frame >= _last) { show_debug_message("film: " + string(_f.count) + " pictures"); game_end(); return; }
    do
    {
        film_step(_f.clip, _s, _f.frame / 60, 1 / 60);
        _f.frame++;
    }
    until (_f.frame >= _last || (_f.frame >= _f.from * 60 && (_f.frame - 1) mod _f.every == 0));
    if (!surface_exists(_out)) _out = surface_create(1920, 1080);
    surface_set_target(_out);
    draw_clear(c_black);
    _s.draw(1920, 1080, _f.every > 4 ? 1 : 2);
    surface_reset_target();
    var _name = "skelplayer_film_" + _f.clip + "_" + string_replace_all(string_format(_f.frame, 4, 0), " ", "0");
    if (_f.every > 1) surface_save(_out, _name + ".png");
    else
    {
        // the whole film: raw pictures (1920 x 1080, 4 bytes each), because writing a PNG takes much longer than drawing it
        var _raw = buffer_create(1920 * 1080 * 4, buffer_fixed, 1);
        buffer_get_surface(_raw, _out, 0);
        buffer_save(_raw, _name + ".raw");
        buffer_delete(_raw);
    }
    _f.count++;
    draw_surface_stretched(_out, 0, 0, display_get_gui_width(), display_get_gui_height());
}

/// One step of a clip. _t: seconds since its start.
function film_step(_clip, _s, _t, _dt)
{
    static now = function(_t, _a) { return _t >= _a - 1 / 120 && _t < _a + 1 / 120; };
    var _first = _t < 0.001, _i, _c;
    switch (_clip)
    {
        case "attack":
            if (_first)
            {
                _s.start();
                repeat (60) _s.update(1 / 60);
                _s.say("rise");
                repeat (112) _s.update(1 / 60);          // it starts as the arms are out and the head breaks the water
                _s.splash(770, KR_SEA + 4, 1);
                _s.shake = 0.8;
            }
            if (now(_t, 0.25)) _s.splash(600, KR_SEA + 4, 0.9);
            if (now(_t, 0.5)) _s.splash(930, KR_SEA + 4, 0.9);
            if (now(_t, 2.35)) _s.say("roar");
            if (now(_t, 4.6)) _s.say("slam_l");
            if (now(_t, 5.55)) skelplayer_machine_fire(_s.hero, "jump");
            if (now(_t, 7.5)) _s.say("roar");
            _s.aim = [780, 300];
            _c = [[0, 600, 440, 1.36], [1.9, 640, 372, 1.02], [2.5, 700, 340, 1.12], [3.9, 740, 330, 1.34], [5.1, 560, 392, 1.06], [6.6, 540, 400, 1.14], [7.6, 740, 330, 1.26], [10, 768, 318, 1.62]];
            break;
        case "bones":
            if (_first)
            {
                _s.start();
                _s.say("calm");
                skelplayer_play(_s.monster, "calm");
                repeat (150) _s.update(1 / 60);
                _s.bone_view = true;
                _s.see = 1;
            }
            if (now(_t, 1.0)) _s.say("roar");
            if (now(_t, 4.2)) _s.say("slam_l");
            _s.bone_view = true;
            _s.sweep = [-400 + 2100 * demo_ease(5.9, 7.1, _t), -100 + 1800 * demo_ease(0, 1.0, _t)];
            _c = [[0, 560, 350, 1.10], [3.0, 800, 320, 1.26], [5.2, 620, 360, 1.04], [8, 690, 350, 1.12]];
            break;
        case "skins":
            if (_first)
            {
                _s.start();
                _s.say("calm");
                skelplayer_play(_s.monster, "calm");
                repeat (150) _s.update(1 / 60);
                _s.change(1);
                repeat (20) _s.update(1 / 60);
            }
            if (now(_t, 1.6)) _s.say("roar");
            if (now(_t, 3.0)) _s.change(2);
            if (now(_t, 5.2)) _s.change(0);
            if (now(_t, 5.9)) _s.say("roar");
            _c = [[0, 730, 330, 1.22], [4, 790, 312, 1.46], [8, 740, 320, 1.26]];
            break;
        case "hits":
            if (_first)
            {
                _s.start();
                _s.say("calm");
                skelplayer_play(_s.monster, "calm");
                repeat (150) _s.update(1 / 60);
            }
            var _shots = [[0.15, 620, 300], [0.5, 560, 260], [0.85, 690, 340], [1.2, 480, 230], [1.55, 640, 260], [1.9, 760, 180], [2.25, 800, 240], [3.0, 560, 300], [3.3, 520, 250], [3.6, 600, 330], [5.6, 740, 210], [5.9, 820, 250], [6.2, 700, 180], [6.5, 760, 260]];
            for (_i = 0; _i < array_length(_shots); _i++)
            {
                if (now(_t, _shots[_i][0])) _s.shoot();
                if (_t < _shots[_i][0] + 0.10) { _s.aim[0] += (_shots[_i][1] - _s.aim[0]) * 0.25; _s.aim[1] += (_shots[_i][2] - _s.aim[1]) * 0.25; break; }
            }
            if (now(_t, 3.7)) _s.say("slam_l");
            if (now(_t, 4.7)) skelplayer_machine_fire(_s.hero, "jump");
            if (now(_t, 6.7)) _s.say("roar");
            _c = [[0, 470, 440, 1.56], [2.4, 560, 400, 1.24], [4.2, 480, 420, 1.30], [6.0, 600, 380, 1.16], [8, 640, 360, 1.08]];
            break;
        case "walker":
            if (_first)
            {
                _s.start();
                _s.want = 210;
                _s.pace = 210;
                _s.place = 260;
                repeat (300) _s.update(1 / 60);
                _s.film_y = _s.height;
            }
            if (now(_t, 6.6)) skelplayer_machine_fire(_s.rider, "wave");
            _s.bone_view = _t > 2.6 && _t < 5.6;
            _s.film_y += (_s.height - _s.film_y) * (1 - exp(-_dt * 1.6));
            _c = demo_path([[0, 130, -160, 1.34], [2.2, 60, -214, 0.98], [5.4, 20, -232, 0.90], [7.6, 40, -262, 1.02], [10, 30, -250, 0.92]], _t);
            _s.update(_dt);
            _s.cam = [_s.place + _c[0], _s.film_y + _c[1], _c[2]];
            return;
        case "jelly":
            if (_first)
            {
                _s.start();
                _s.cam = [640, 360, 1];
                for (_i = 180; _i > 0; _i--) { film_orb(_s, -_i / 60); _s.update(1 / 60); }
            }
            film_orb(_s, _t);
            _s.update(_dt);
            var _j = _s.jellies[0];
            _c = [lerp(_j.px, _s.orb[0], 0.35), lerp(_j.py, _s.orb[1], 0.35) + 50];
            if (_first) { _s.film_x = _c[0]; _s.film_y = _c[1]; }
            _s.film_x += (_c[0] - _s.film_x) * (1 - exp(-_dt * 1.3));
            _s.film_y += (_c[1] - _s.film_y) * (1 - exp(-_dt * 1.3));
            _s.cam = [_s.film_x, _s.film_y, demo_path([[0, 1.18], [4, 1.10], [7, 1.32], [10, 1.02]], _t)[0]];
            return;
        case "meadow":
            film_meadow(_s, _t, _dt, now);
            return;
        case "crowd":
            if (_first)
            {
                _s.start();
                _s.cam = [400, 470, 1.2];
                _s.view = [1280, 720];
                _s.seen_from = 400;
                repeat (30) _s.update(1 / 60);
                _s.say("rise");
                repeat (40) _s.update(1 / 60);
                _s.cam[2] = 0.84;                        // the crowd fills the widest view
                _s.fill(500);
            }
            if (now(_t, 3.6)) _s.say("roar");
            if (now(_t, 6.2)) _s.say("slam_l");
            _s.look = [500, 760];
            _c = demo_path([[0, 420, 600, 1.75], [2.4, 560, 440, 0.96], [5.6, 680, 422, 0.90], [9, 760, 418, 0.86]], _t);
            _s.cam = [_c[0], _c[1], _c[2]];
            _s.update(_dt);
            var _z = _s.cam[2];
            _s.cam[2] = 0.84;
            _s.move(_dt);
            _s.cam[2] = _z;
            return;
    }
    // the clips with the boat
    _s.look = [_s.boat_x, _s.boat_y - 60];
    _s.cam = demo_path(_c, _t);
    if (_clip != "bones") _s.sweep = [-400, 1700];
    _s.update(_dt);
}

/// The way of the light in the deep sea: wide turns that end near the middle.
function film_orb(_s, _t)
{
    _s.orb = [660 + 400 * sin(_t * 0.92 + 0.5) + 70 * sin(_t * 2.1), 300 + 210 * sin(_t * 1.37 + 1.2) + 40 * cos(_t * 2.6)];
}

function film_meadow(_s, _t, _dt, _now)
{
    var _i;
    if (_t < 0.001)
    {
        _s.start();
        _s.place = -300;
        for (_i = 0; _i < 60; _i++) _s.update(1 / 60, 1);
        _s.film_x = _s.place;
        array_push(_s.hats, [860, 1], [2150, 2]);
        for (_i = 0; _i < 9; _i++) _s.add_balloon(1250 + _i * 190 + random_range(-40, 40), 300 - 90 * (_i mod 3) + random_range(-20, 20), _i mod 6, -6);
    }
    // what a player would press
    var _go = _t < 7.6 ? 1 : (_t < 8.0 ? 0.5 : 0);
    if (_now(_t, 1.5) || _now(_t, 5.1)) skelplayer_machine_fire(_s.hero, "jump");
    _s.aiming = _t > 3.1;
    if (_now(_t, 9.3)) _s.aiming = false;
    if (_t > 9.3) _s.aiming = false;
    if (_now(_t, 9.55)) skelplayer_machine_fire(_s.hero, "wave");
    if (_s.aiming && array_length(_s.balloons) > 0)
    {
        var _b = undefined, _far = 100000;
        for (_i = 0; _i < array_length(_s.balloons); _i++)
        {
            var _d = point_distance(_s.balloons[_i][0], _s.balloons[_i][1], _s.place + 180, 340);
            if (_d < _far && _s.balloons[_i][0] > _s.place + 40) { _far = _d; _b = _s.balloons[_i]; }
        }
        if (_b != undefined)
        {
            var _bx = _b[0] + 9 * sin(_b[5] * 1.6), _by = _b[1] - 44, _k = 1 - exp(-_dt * 14);
            _s.aim = [_s.aim[0] + (_bx - _s.aim[0]) * _k, _s.aim[1] + (_by - _s.aim[1]) * _k];
            if (_far < 620 && point_distance(_s.aim[0], _s.aim[1], _bx, _by) < 26) _s.shoot();
        }
    }
    else _s.aim = [_s.place + 320, _s.hero.y - 190];
    _s.update(_dt, _go);
    _s.film_x += (_s.place + _s.pace * 0.42 - _s.film_x) * (1 - exp(-_dt * 2.6));
    var _c = demo_path([[0, -150, 1.45], [2.6, -206, 1.12], [7.6, -232, 1.0], [9.4, -164, 1.5], [11, -156, 1.62]], _t);
    _s.cam = [_s.film_x + 60 / _c[1], _s.level - 8 + _c[0], _c[1]];
}
