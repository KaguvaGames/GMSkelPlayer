// The crowd: 1 to 500 of Kip run along a beach, live or recorded, while the kraken rises from the evening sea.

function BeachScene() : KrakenScene() constructor
{
    ashore = true;
    p_day = uniform(shd_demo_day, ["time", "cam", "sun", "pal"]);
    p_sand = uniform(shd_demo_sand, ["beach", "tint"]);
    pal = [0.20, 0.20, 0.48, 0.80, 0.40, 0.55, 1.0, 0.70, 0.46, 1.0, 0.60, 0.32, 0.60, 0.36, 0.50, 0.40, 0.24, 0.38, 0.44, 0.28, 0.50];
    light = { sun: [-0.62, -0.50, 0.42, 1.05], tint: [1.0, 0.72, 0.50], fill: [0.30, 0.28, 0.44], bounce: [0.26, 0.14, 0.12], haze: [0.80, 0.52, 0.48] };
    people = []; clips = []; count = 100; live = false; beach_low = 812; calls = 0; t_update = 0; t_draw = 0; seen_from = 640; hurry = 1;
    static wear = ["explorer", "knight", "pajama"];

    /// Recorded rounds of running in all mixes of clothes and hats, and some that jump or wave.
    static record = function()
    {
        var _i, _sk = global.demo.big;
        for (_i = 0; _i < 9; _i++) array_push(clips, skelplayer_clip_create(_sk, "run", ["outfit/" + wear[_i mod 3], "hat/" + (_i < 3 ? wear[_i] : (_i < 6 ? wear[(_i + 1) mod 3] : "none"))], 60));
        for (_i = 0; _i < 3; _i++) array_push(clips, skelplayer_clip_create(_sk, "jump", ["outfit/" + wear[_i], "hat/" + wear[_i]], 60));
    };

    /// _n people, those far away first.
    static fill = function(_n)
    {
        if (array_length(clips) == 0) record();
        if (array_length(people) == _n) return;
        people = [];
        for (var _i = 0; _i < _n; _i++)
        {
            var _z = _n == 1 ? 0.6 : power((_i + 0.5) / _n, 0.80), _size = 0.27 + 0.44 * _z;
            array_push(people, { px: seen_from + random_range(-900, 900), py: lerp(566, beach_low, _z), size: _size, clip: random(1) < 0.10 ? 9 + irandom(2) : irandom(8), shift: random(2), pace: random_range(300, 400), ch: undefined, shade: random_range(0.86, 1.0) });
        }
    };

    static move = function(_dt)
    {
        var _t = get_timer(), _i, _p, _half = view[0] / 2 / cam[2] + 110;
        for (_i = 0; _i < array_length(people); _i++)
        {
            _p = people[_i];
            _p.px += _p.pace * _p.size * 1.35 * _dt * hurry;
            if (_p.px > cam[0] + _half) _p.px -= _half * 2;
            if (_p.px < cam[0] - _half) _p.px += _half * 2;
            if (live)
            {
                if (_p.ch == undefined)
                {
                    _p.ch = skelplayer_create(global.demo.big, 0, 0, ["outfit/" + wear[_p.clip mod 3], "hat/" + wear[_p.clip mod 3]]);
                    skelplayer_play(_p.ch, "run");
                    skelplayer_update(_p.ch, _p.shift);
                }
                _p.ch.x = _p.px; _p.ch.y = _p.py; _p.ch.xscale = _p.size; _p.ch.yscale = _p.size;
                skelplayer_update(_p.ch, _dt);
            }
        }
        t_update = lerp(t_update, (get_timer() - _t) / 1000, 0.1);
    };

    static draw_people = function()
    {
        var _t = get_timer(), _i, _p, _old = matrix_get(matrix_world), _z = _old[0], _n = array_length(people);
        if (live)
        {
            skelplayer_batch_begin();
            for (_i = 0; _i < _n; _i++) if (people[_i].ch != undefined) skelplayer_batch_add(people[_i].ch);
            calls = skelplayer_batch_end();
        }
        else
        {
            // a clip sets the world matrix itself, so the camera is worked in here
            skelplayer_clip_begin();
            for (_i = 0; _i < _n; _i++)
            {
                _p = people[_i];
                var _sx = _old[12] + _p.px * _z, _sy = _old[13] + _p.py * _z, _s = _p.size * _z, _far = clamp((_p.size - 0.27) / 0.44, 0, 1);
                skelplayer_clip_draw(clips[_p.clip], time + _p.shift, _sx + 5 * _s, _sy - 4 * _s, _s, -_s * 0.42, 0, c_black, 0.26);
                skelplayer_clip_draw(clips[_p.clip], time + _p.shift, _sx, _sy, _s, _s, 0, merge_colour(make_colour_rgb(232, 170, 160), make_colour_rgb(255 * _p.shade, 232 * _p.shade, 216 * _p.shade), 0.35 + 0.65 * _far));
            }
            skelplayer_clip_end();
            matrix_set(matrix_world, _old);
            calls = _n * 2;
        }
        t_draw = lerp(t_draw, (get_timer() - _t) / 1000, 0.1);
    };

    static draw = function(_w, _h, _k)
    {
        open(_w, _h, _k, shake * 9 * sin(time * 61), shake * 8 * sin(time * 47));
        var _s = seen();
        gpu_set_blendenable(false);
        shader_set(shd_demo_day);
        shader_set_uniform_f(p_day.time, time);
        shader_set_uniform_f(p_day.cam, cam[0], cam[1], 1, 452 - cam[1]);
        shader_set_uniform_f(p_day.sun, 300 - cam[0] * 0.94, 330 - cam[1], 44, 1);
        shader_set_uniform_f_array(p_day.pal, pal);
        quad(_s[0], _s[1], _s[2], _s[3]);
        shader_reset();
        gpu_set_blendenable(true);
        sea(436, 2, 0.06, KR_SEA + 60, 0);
        if (state != "under") draw_monster();
        blend_over();
        draw_drops(0);
        gpu_set_blendmode(bm_add);
        draw_drops(3);
        blend_over();
        sea(KR_SEA, 8, 0.38, 660, 0);
        shader_set(shd_demo_sand);
        shader_set_uniform_f(p_sand.beach, 548, beach_low + 20, time, 300 + cam[0] * 0.06);
        shader_set_uniform_f(p_sand.tint, 0.92, 0.66, 0.46, 0.44, 0.28, 0.28, 1.0, 0.72, 0.46);
        quad(_s[0], 520, _s[2], max(_s[3], 530));
        shader_reset();
        draw_people();
        blend_over();
        draw_drops(2);
        close(_w, _h);
    };

    static free_beach = function()
    {
        for (var _i = 0; _i < array_length(clips); _i++) skelplayer_clip_free(clips[_i]);
        free();
    };
}

function demo_crowd(_dt)
{
    var _d = global.demo;
    if (_d.crowd == undefined) _d.crowd = new BeachScene();
    var _s = _d.crowd;
    if (_s.problem != "") { demo_text(20, 90, _s.problem, c_red); return; }
    if (!_s.ready)
    {
        if (!skelplayer_is_ready(_s.sk_kraken) || !skelplayer_is_ready(_s.sk_boat) || sprite_get_width(_s.lean_kraken) < 2) return;
        _s.start();
    }
    _s.fill(_s.count);
    var _wide = _d.w > _d.h;
    _s.cam = [_wide ? 640 : 700, _wide ? 430 : 470, _wide ? 0.90 : 0.80];
    _s.play(_dt, _d.mx, _d.my, false);
    _s.move(_dt);
    _s.draw(_d.w, _d.h, window_get_height() / _d.h * demo_sharp());
    _d.buttons = [];
    var _hit = demo_choices(6, 62, _d.w - 12, ["1", "10", "100", "500", "live", "recorded"], _s.live ? "live" : "recorded");
    if (_hit == "live" || _hit == "recorded") _s.live = _hit == "live";
    else if (_hit != "") _s.count = real(_hit);
    demo_text(12, 62 + _d.used + 14, string(_s.count) + " characters, " + (_s.live ? "live" : "recorded") + ": posing " + string_format(_s.t_update, 1, 1) + " ms, drawing " + string_format(_s.t_draw, 1, 1) + " ms, " + string(_s.calls) + " draw calls", c_white, min(1.25, (_d.w - 24) / 560));
}
