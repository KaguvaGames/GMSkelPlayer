// The demo of GMSkelPlayer: a gallery, a small shooting range and a crowd. Everything is drawn on the GUI layer, so it fits any screen.

#macro DEMO_INK make_colour_rgb(34, 40, 58)
#macro DEMO_PAPER make_colour_rgb(247, 243, 232)
#macro DEMO_ACCENT make_colour_rgb(238, 106, 66)
#macro DEMO_SKY make_colour_rgb(158, 199, 219)
#macro DEMO_GROUND make_colour_rgb(109, 156, 121)

function demo_text(xx, yy, text, colour = DEMO_INK, scale = 1.25, align = fa_left) {
    draw_set_halign(align);
    draw_set_valign(fa_middle);
    draw_set_colour(colour);
    draw_set_alpha(1);
    draw_text_transformed(xx, yy, text, scale, scale, 0);
}

/// A button. True in the step it is pressed.
function demo_button(xx, yy, w, h, label, on = false) {
    array_push(global.demo.buttons, [xx, yy, w, h]);
    var inside = point_in_rectangle(global.demo.mx, global.demo.my, xx, yy, xx + w, yy + h);
    draw_set_alpha(1);
    draw_set_colour(on ? DEMO_ACCENT : DEMO_PAPER);
    draw_roundrect_ext(xx, yy, xx + w, yy + h, 14, 14, false);
    draw_set_colour(inside ? DEMO_ACCENT : DEMO_INK);
    draw_roundrect_ext(xx, yy, xx + w, yy + h, 14, 14, true);
    var scale = min(1.25, (w - 10) / max(1, string_width(label)));
    demo_text(xx + w / 2, yy + h / 2, label, on ? c_white : DEMO_INK, scale, fa_center);
    return inside && global.demo.pressed;
}

/// Rows of buttons that fill a width. Returns the label that was pressed, or "". `rows` gets the height used.
function demo_choices(xx, yy, width, labels, current) {
    var n = array_length(labels), each = max(1, min(n, floor(width / 122))), w = width / each, hit = "";
    for (var i = 0; i < n; i++) if (demo_button(xx + (i mod each) * w + 3, yy + (i div each) * 46, w - 6, 40, labels[i], labels[i] == current)) hit = labels[i];
    global.demo.used = ceil(n / each) * 46;
    return hit;
}

function demo_ground(yy) {
    var d = global.demo;
    draw_set_alpha(1);
    draw_set_colour(DEMO_SKY);
    draw_rectangle(0, 0, d.w, d.h, false);
    draw_set_colour(DEMO_GROUND);
    draw_rectangle(0, yy, d.w, d.h, false);
}

function demo_begin() {
    global.demo = { w: 1280, h: 720, mx: 0, my: 0, pressed: false, held: false, buttons: [], used: 0, page: "Kraken", sk: undefined, message: "", sound_on: false, time: 0,
        kraken: undefined, gallery: undefined, game: undefined, crowd: undefined };
    var d = global.demo;
    d.sk = skelplayer_load("kip.json");
    if (d.sk == undefined) d.message = skelplayer_get_error();
}

/// The GUI gets the shape of the window: 720 high, or 540 wide when it stands upright.
function demo_screen() {
    var d = global.demo, w = window_get_width(), h = window_get_height();
    if (os_browser != browser_not_a_browser) {
        w = browser_width;
        h = browser_height;
        if (w != window_get_width() || h != window_get_height()) window_set_size(w, h);
    }
    if (w < 1 || h < 1) return;
    // the GUI is fitted to the application surface's shape, so that has to follow the window
    if (surface_exists(application_surface) && (surface_get_width(application_surface) != w || surface_get_height(application_surface) != h)) surface_resize(application_surface, w, h);
    if (w >= h) {
        d.h = 720;
        d.w = round(720 * w / h);
    }
    else {
        d.w = 540;
        d.h = round(540 * h / w);
    }
    display_set_gui_size(d.w, d.h);
    d.mx = device_mouse_x_to_gui(0);
    d.my = device_mouse_y_to_gui(0);
    d.pressed = device_mouse_check_button_pressed(0, mb_left);
    d.held = device_mouse_check_button(0, mb_left);
}

/// Whether the pointer is on one of the buttons drawn last.
function demo_on_button() {
    var d = global.demo;
    for (var i = 0; i < array_length(d.buttons); i++) if (point_in_rectangle(d.mx, d.my, d.buttons[i][0], d.buttons[i][1], d.buttons[i][0] + d.buttons[i][2], d.buttons[i][1] + d.buttons[i][3])) return true;
    return false;
}

function demo_draw() {
    var d = global.demo, dt = min(0.1, delta_time / 1000000);
    d.time += dt;
    if (d.sk == undefined) {
        demo_text(20, 40, "The character did not load: " + d.message, c_red);
        return;
    }
    if (!skelplayer_is_ready(d.sk)) {
        demo_text(d.w / 2, d.h / 2, "Loading...", c_white, 2, fa_center);
        return;
    }
    switch (d.page) {
        case "Kraken": demo_kraken(dt); break;
        case "Gallery": demo_gallery(dt); break;
        case "Range": demo_range(dt); break;
        case "Crowd": demo_crowd(dt); break;
    }
    var pages = ["Kraken", "Gallery", "Range", "Crowd"], w = min(130, (d.w - 130) / 4), k;
    var list = d.buttons;
    for (k = 0; k < 4; k++) if (demo_button(10 + k * w, 10, w - 6, 44, pages[k], d.page == pages[k])) d.page = pages[k];
    demo_text(d.w - 12, 32, string(round(fps)) + " fps", d.page == "Kraken" ? c_white : DEMO_INK, 1.25, fa_right);
}

// ---- gallery --------------------------------------------------------------------------------------

function demo_gallery(dt) {
    var d = global.demo, g = d.gallery, wide = d.w > d.h, hit, yy;
    if (g == undefined) {
        g = { ch: skelplayer_create(d.sk, 0, 0, ["outfit/explorer", "hat/explorer"]), outfit: "explorer", hat: "explorer", flip: 1, bones: false, rate: 1, part: "", aim: false };
        skelplayer_play(g.ch, "idle");
        skelplayer_on(g.ch, "event", demo_gallery_event);
        d.gallery = g;
    }
    var ch = g.ch, panel = wide ? 400 : d.w, px = wide ? d.w - panel : 0;
    ch.x = wide ? (d.w - panel) / 2 : d.w / 2;
    ch.y = wide ? d.h - 90 : d.h * 0.5;
    var size = wide ? 1.75 : min(1.5, d.h * 0.5 / 340);
    ch.xscale = lerp(ch.xscale, size * g.flip, min(1, dt * 14));
    ch.yscale = size;
    if (g.aim) {
        // The hand follows the pointer, and the head turns a little.
        g.flip = d.mx < ch.x ? -1 : 1;
        skelplayer_bone_set_position(ch, "aim", d.mx, d.my);
    }
    skelplayer_set_speed(ch, g.rate);
    skelplayer_update(ch, dt);

    demo_ground(ch.y - 12);
    skelplayer_draw(ch);
    if (g.bones) skelplayer_draw_debug(ch);
    g.part = skelplayer_slot_at(ch, d.mx, d.my);
    var box = skelplayer_hit_point(ch, d.mx, d.my);
    demo_text(12, 78, g.part == "" ? "Point at the character" : "Slot: " + g.part + (box == "" ? "" : "   hit area: " + box), DEMO_INK, 1.1);
    if (d.pressed && box != "" && !demo_on_button()) skelplayer_play_once(ch, "hurt", 2);
    d.buttons = [];

    yy = wide ? 66 : d.h * 0.5 + 12;
    draw_set_colour(DEMO_PAPER);
    draw_set_alpha(0.55);
    draw_rectangle(px, yy - 8, d.w, d.h, false);
    px += 8;
    panel -= 16;
    demo_text(px + 4, yy + 10, "Animation");
    yy += 24;
    hit = demo_choices(px, yy, panel, ["idle", "walk", "run", "jump", "wave"], skelplayer_get_animation(ch));
    if (hit != "") {
        skelplayer_play(ch, hit, hit != "jump" && hit != "wave", 0.2, 0, true);
        if (hit == "jump" || hit == "wave") skelplayer_queue(ch, "idle");
    }
    yy += d.used;
    demo_text(px + 4, yy + 10, "On top of it");
    yy += 24;
    hit = demo_choices(px, yy, panel, ["aim at pointer", "shoot", "hurt"], g.aim ? "aim at pointer" : "");
    if (hit == "aim at pointer") {
        g.aim = !g.aim;
        if (g.aim) skelplayer_play(ch, "aim", true, 0.2, 1);
        else {
            skelplayer_stop(ch, 1, 0.2);
            skelplayer_bone_release(ch, "aim");
        }
    }
    if (hit == "shoot") skelplayer_play_once(ch, "shoot", 3, 0.05);
    if (hit == "hurt") skelplayer_play_once(ch, "hurt", 2);
    yy += d.used;
    demo_text(px + 4, yy + 10, "Clothes");
    yy += 24;
    hit = demo_choices(px, yy, panel, ["explorer", "knight", "pajama"], g.outfit);
    if (hit != "") g.outfit = hit;
    yy += d.used;
    demo_text(px + 4, yy + 10, "Hat");
    yy += 24;
    var hat = demo_choices(px, yy, panel, wide ? ["explorer", "knight", "pajama", "none"] : ["explorer", "knight", "pajama", "none"], g.hat);
    if (hat != "") g.hat = hat;
    if (hit != "" || hat != "") skelplayer_set_skin(ch, ["outfit/" + g.outfit, "hat/" + g.hat]);
    yy += d.used;
    demo_text(px + 4, yy + 10, "View");
    yy += 24;
    hit = demo_choices(px, yy, panel, ["flip", "slow", "bones"], "");
    if (hit == "flip") g.flip = -g.flip;
    if (hit == "slow") g.rate = g.rate == 1 ? 0.25 : 1;
    if (hit == "bones") g.bones = !g.bones;
}

function demo_gallery_event(ch, e) {
    switch (e.name) {
        case "step": audio_play_sound(snd_step, 0, false, e.volume); break;
        case "jump": audio_play_sound(snd_jump, 0, false, 0.5); break;
        case "land": audio_play_sound(snd_step, 0, false, 1); break;
        case "shoot": audio_play_sound(snd_shot, 0, false, 0.4); break;
    }
}

// ---- range: a state machine, aiming, shots and hit areas ----------------------------------------------

function demo_range(dt) {
    var d = global.demo, g = d.game, i, k;
    if (g == undefined) {
        g = { hero: skelplayer_create(d.sk, 200, 0, ["outfit/knight", "hat/knight"]), others: [], shots: [], x: 200, vx: 0, hits: 0, wait: 0, balloon: demo_balloon(), clothes: 1 };
        skelplayer_machine_start(g.hero, "hero");
        skelplayer_machine_set(g.hero, "aim", true);
        skelplayer_on(g.hero, "event", demo_range_event);
        skelplayer_attach_sprite(g.hero, "hand_b", g.balloon, 0, 4, 0, 1, 1, 0);
        for (i = 0; i < 2; i++) {
            var o = skelplayer_create(d.sk, 0, 0, i ? ["outfit/pajama", "hat/pajama"] : ["outfit/explorer", "hat/explorer"]);
            skelplayer_play(o, "idle");
            skelplayer_update(o, i * 0.7);
            array_push(g.others, o);
        }
        d.game = g;
    }
    var floor_y = d.h * (d.w > d.h ? 0.8 : 0.68), size = d.w > d.h ? 1 : 0.8, move = 0, hero = g.hero, over = demo_on_button();
    demo_ground(floor_y - 8);

    // Walking with A and D, the arrow keys or the buttons.
    d.buttons = [];
    var by = d.h - 84, bw = min(96, (d.w - 24) / 5);
    demo_button(12, by, bw, 70, "<");
    demo_button(12 + bw + 6, by, bw, 70, ">");
    if (d.held && point_in_rectangle(d.mx, d.my, 12, by, 12 + bw, by + 70)) move = -1;
    if (d.held && point_in_rectangle(d.mx, d.my, 18 + bw, by, 18 + bw * 2, by + 70)) move = 1;
    if (keyboard_check(ord("A")) || keyboard_check(vk_left)) move = -1;
    if (keyboard_check(ord("D")) || keyboard_check(vk_right)) move = 1;
    if (demo_button(d.w - bw - 12, by, bw, 70, "jump") || keyboard_check_pressed(vk_space)) skelplayer_machine_fire(hero, "jump");
    if (demo_button(d.w - bw * 2 - 18, by, bw, 70, "clothes")) {
        g.clothes = (g.clothes + 1) mod 3;
        var wear = ["explorer", "knight", "pajama"][g.clothes];
        skelplayer_set_skin(hero, ["outfit/" + wear, "hat/" + wear]);
    }
    g.vx += clamp(move * 330 - g.vx, -900 * dt, 900 * dt);
    g.x = clamp(g.x + g.vx * size * dt, 50, d.w - 50);
    skelplayer_machine_set(hero, "speed", abs(g.vx) / 165);
    hero.x = g.x;
    hero.y = floor_y;
    hero.yscale = size;
    // It faces what it aims at.
    if (!over || move == 0) hero.xscale = d.mx < hero.x ? -size : size;
    if (!over) skelplayer_bone_set_position(hero, "aim", d.mx, d.my);
    g.wait -= dt;
    if (d.held && !over && g.wait <= 0 && d.my > 60) {
        g.wait = 0.25;
        skelplayer_machine_fire(hero, "shoot");
    }
    skelplayer_update(hero, dt);

    for (i = 0; i < array_length(g.others); i++) {
        k = g.others[i];
        k.x = d.w * (i ? 0.88 : 0.6);
        k.y = floor_y;
        k.xscale = k.x > hero.x ? -size : size;
        k.yscale = size;
        skelplayer_update(k, dt);
    }
    for (i = array_length(g.shots) - 1; i >= 0; i--) {
        var s = g.shots[i], nx = s[0] + s[2] * dt, ny = s[1] + s[3] * dt, gone = nx < -20 || nx > d.w + 20 || ny < -20 || ny > d.h;
        for (k = 0; k < array_length(g.others) && !gone; k++) if (skelplayer_hit_line(g.others[k], s[0], s[1], nx, ny) != "") {
            gone = true;
            g.hits++;
            skelplayer_play_once(g.others[k], "hurt", 2);
            audio_play_sound(snd_hit, 0, false, 0.5);
        }
        s[0] = nx;
        s[1] = ny;
        if (gone) array_delete(g.shots, i, 1);
    }

    // All three in one batch: they share a picture page.
    skelplayer_batch_begin();
    for (i = 0; i < array_length(g.others); i++) skelplayer_batch_add(g.others[i]);
    skelplayer_batch_add(hero);
    skelplayer_batch_end();
    draw_set_colour(c_yellow);
    for (i = 0; i < array_length(g.shots); i++) draw_circle(g.shots[i][0], g.shots[i][1], 5 * size, false);
    demo_text(12, 78, "Hold to shoot, A and D to walk, SPACE to jump.  Hits: " + string(g.hits), DEMO_INK, min(1.25, (d.w - 24) / 440));
    demo_text(12, 104, "State: " + skelplayer_machine_get_state(hero, "body") + " / " + skelplayer_machine_get_state(hero, "arm"), DEMO_INK, 1.1);
}

function demo_range_event(ch, e) {
    demo_gallery_event(ch, e);
    if (e.name != "shoot") return;
    // The pose is up to date here, so the shot starts where the muzzle is drawn.
    var p = skelplayer_bone_get_position(ch, "muzzle"), d = global.demo, a = point_direction(p[0], p[1], d.mx, d.my);
    array_push(d.game.shots, [p[0], p[1], lengthdir_x(1100, a), lengthdir_y(1100, a)]);
}

/// A balloon drawn by code, to show a sprite of the game in the character's hand.
function demo_balloon() {
    var s = surface_create(64, 128);
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
    draw_set_alpha(1);
    draw_set_colour(DEMO_INK);
    draw_line_width(32, 60, 32, 127, 2);
    draw_ellipse(6, 2, 58, 62, false);
    draw_set_colour(make_colour_rgb(228, 74, 92));
    draw_ellipse(9, 5, 55, 59, false);
    draw_set_colour(make_colour_rgb(250, 170, 176));
    draw_ellipse(17, 12, 29, 28, false);
    gpu_set_blendmode(bm_normal);
    surface_reset_target();
    var r = sprite_create_from_surface(s, 0, 0, 64, 128, false, false, 32, 127);
    surface_free(s);
    return r;
}

// ---- crowd ------------------------------------------------------------------------------------------

function demo_crowd(dt) {
    var d = global.demo, g = d.crowd, i, c;
    if (g == undefined) {
        g = { count: 100, mode: "recorded", list: [], clips: [], calls: 0, t_update: 0, t_draw: 0 };
        d.crowd = g;
    }
    demo_crowd_fill(g);
    var top = 190, size = clamp(sqrt((d.w * (d.h - top)) / g.count) / 190, 0.2, 1), n = g.count, t0 = get_timer();
    demo_ground(top - 30);
    if (g.mode == "live") for (i = 0; i < n; i++) skelplayer_update(g.list[i].ch, dt);
    var t1 = get_timer();
    if (g.mode == "live") skelplayer_batch_begin(); else skelplayer_clip_begin();
    for (i = 0; i < n; i++) {
        c = g.list[i];
        c.x += c.speed * size * dt;
        if (c.x > d.w + 60) c.x = -60;
        if (c.x > d.w + 70) c.x = random(d.w);
        var yy = lerp(min(top - 30 + 345 * size, d.h - 20), d.h - 20, n == 1 ? 0.8 : i / (n - 1));   // the hats of the first row stay below the text
        if (g.mode == "live") {
            c.ch.x = c.x;
            c.ch.y = yy;
            c.ch.xscale = size;
            c.ch.yscale = size;
            c.ch.seen_x = c.ch.x;
            skelplayer_batch_add(c.ch);
        }
        else skelplayer_clip_draw(g.clips[c.clip], d.time + c.phase, c.x, yy, size, size);
    }
    if (g.mode == "live") g.calls = skelplayer_batch_end();
    else {
        skelplayer_clip_end();
        g.calls = n;
    }
    g.t_update = lerp(g.t_update, (t1 - t0) / 1000, 0.1);
    g.t_draw = lerp(g.t_draw, (get_timer() - t1) / 1000, 0.1);
    d.buttons = [];
    var hit = demo_choices(6, 62, d.w - 12, ["1", "10", "100", "500", "live", "recorded"], "");
    if (hit == "live" || hit == "recorded") g.mode = hit;
    else if (hit != "") g.count = real(hit);
    demo_text(12, 62 + d.used + 14, string(g.count) + " characters, " + g.mode + ": posing " + string_format(g.t_update, 1, 1) + " ms, drawing " + string_format(g.t_draw, 1, 1) + " ms, " + string(g.calls) + " draw calls", DEMO_INK, min(1.25, (d.w - 24) / 560));
}

function demo_crowd_fill(g) {
    static wear = ["explorer", "knight", "pajama"];
    var d = global.demo, i, w;
    if (array_length(g.clips) == 0) for (i = 0; i < 6; i++) {
        w = wear[i mod 3];
        array_push(g.clips, skelplayer_clip_create(d.sk, i < 3 ? "walk" : "run", ["outfit/" + w, "hat/" + w], 30));
    }
    while (array_length(g.list) < g.count) {
        i = irandom(5);
        w = wear[i mod 3];
        var ch = skelplayer_create(d.sk, 0, 0, ["outfit/" + w, "hat/" + w]), phase = random(2);
        skelplayer_play(ch, i < 3 ? "walk" : "run");
        skelplayer_update(ch, phase);
        array_push(g.list, { ch: ch, clip: i, phase: phase, speed: i < 3 ? 165 : 330, x: random(d.w) });
    }
}

// ---- speed test ---------------------------------------------------------------------------------------

/// Measures posing and drawing with 1, 10, 100 and 500 characters, and writes a table.
function demo_speed_begin() {
    global.speed = { rows: [], at: 0, frame: 0, sum_u: 0, sum_d: 0, sum_f: 0, best_u: infinity, best_d: infinity, calls: 0, list: [], clips: [], lines: [], done: false, quit_in: 30 };
    var modes = ["live", "recorded", "still"], counts = [1, 10, 100, 500];
    for (var m = 0; m < 3; m++) for (var i = 0; i < 4; i++) array_push(global.speed.rows, [modes[m], counts[i]]);
    game_set_speed(os_browser == browser_not_a_browser ? 1000 : 60, gamespeed_fps);
}

/// Writes a line at once, so that a run that is stopped still leaves what it measured.
function demo_speed_note(s, line) {
    array_push(s.lines, line);
    show_debug_message("[skelplayer] " + line);
    if (test_web()) return;
    var f = file_text_open_append("skelplayer_log.txt");
    file_text_write_string(f, line);
    file_text_writeln(f);
    file_text_close(f);
}

/// Where the time of one character goes, in microseconds.
function demo_speed_stages(s) {
    var sk = global.demo.sk, c = skelplayer_create(sk, 300, 300, ["outfit/knight", "hat/knight"]), n = 200, i, t, names = ["tracks", "setup pose", "animation", "bones, constraints", "room", "vertices"], best = array_create(6, infinity), text = "one character, best of 200, microseconds: ";
    skelplayer_play(c, "run");
    skelplayer_batch_begin();
    for (i = 0; i < n; i++) {
        t = get_timer(); __skelplayer_advance(c, 1 / 60); c.physics_dt = 1 / 60; best[0] = min(best[0], get_timer() - t);
        t = get_timer(); __skelplayer_pose_reset(c); best[1] = min(best[1], get_timer() - t);
        t = get_timer(); __skelplayer_apply_tracks(c); best[2] = min(best[2], get_timer() - t);
        t = get_timer(); __skelplayer_finish(c); best[3] = min(best[3], get_timer() - t);
        t = get_timer(); var m = __skelplayer_room(c); best[4] = min(best[4], get_timer() - t);
        t = get_timer(); __skelplayer_emit(__skelplayer_batch(), c, m); best[5] = min(best[5], get_timer() - t);
    }
    skelplayer_batch_end();
    for (i = 0; i < 6; i++) text += names[i] + " " + string_format(best[i], 1, 0) + (i < 5 ? ", " : "");
    // The same vertices without the mask of the eyes: the difference is what a mask costs.
    var m2 = __skelplayer_room(c);
    skelplayer_clear_attachment(c, "eye_clip");
    skelplayer_batch_begin();
    var least = infinity;
    repeat (n) {
        t = get_timer();
        __skelplayer_emit(__skelplayer_batch(), c, m2);
        least = min(least, get_timer() - t);
    }
    skelplayer_batch_end();
    text += "; vertices without the eye mask " + string_format(least, 1, 0);
    demo_speed_note(s, text);
    // A fixed piece of work, to compare machines and to notice a busy one.
    var acc = 0, total = 0;
    least = infinity;
    repeat (20) {
        t = get_timer();
        for (i = 0; i < 10000; i++) acc = (acc + i * 3) mod 1000;
        t = get_timer() - t;
        least = min(least, t);
        total += t;
    }
    demo_speed_note(s, "machine: 10000 rounds of a simple loop take " + string_format(least / 1000, 1, 2) + " ms at best, " + string_format(total / 20000, 1, 2) + " on average (far apart: the machine is busy)");
    skelplayer_destroy(c);
}

function demo_speed_draw() {
    var s = global.speed, sk = global.demo.sk, i, frames = 60;
    if (!skelplayer_is_ready(sk)) return;
    if (s.done) {
        s.quit_in--;
        if (s.quit_in == 0 && os_browser == browser_not_a_browser) game_end();
        return;
    }
    if (array_length(s.clips) == 0) {
        var t = get_timer();
        array_push(s.clips, skelplayer_clip_create(sk, "run", ["outfit/knight", "hat/knight"]));
        demo_speed_note(s, "recording run: " + string((get_timer() - t) / 1000) + " ms, " + string(sk.bone_count) + " bones, " + string(vertex_get_number(s.clips[0].buffer)) + " vertices in " + string(s.clips[0].count) + " frames");
        demo_speed_stages(s);
        demo_speed_note(s, "mode, characters, posing best ms, drawing best ms, posing ms, drawing ms, whole frame ms, draw calls");
        repeat (500) {
            var c = skelplayer_create(sk, 0, 0, ["outfit/knight", "hat/knight"]);
            skelplayer_play(c, "run");
            skelplayer_update(c, random(2));
            array_push(s.list, c);
        }
    }
    var row = s.rows[s.at], mode = row[0], n = row[1], t0 = get_timer(), t1, t2, calls = 0;
    if (mode == "live") for (i = 0; i < n; i++) skelplayer_update(s.list[i], 1 / 60);
    t1 = get_timer();
    if (mode == "recorded") {
        skelplayer_clip_begin();
        for (i = 0; i < n; i++) skelplayer_clip_draw(s.clips[0], s.frame / 60 + i * 0.13, 60 + (i mod 32) * 38, 120 + (i div 32) * 36, 0.5, 0.5);
        skelplayer_clip_end();
        calls = n;
    }
    else {
        skelplayer_batch_begin();
        for (i = 0; i < n; i++) {
            var ch = s.list[i];
            if (mode == "live") {
                ch.x = 60 + (i mod 32) * 38;
                ch.y = 120 + (i div 32) * 36;
                ch.xscale = 0.5;
                ch.yscale = 0.5;
            }
            skelplayer_batch_add(ch);
        }
        calls = skelplayer_batch_end();
    }
    t2 = get_timer();
    if (s.frame >= 10) {
        s.sum_u += t1 - t0;
        s.sum_d += t2 - t1;
        s.best_u = min(s.best_u, t1 - t0);
        s.best_d = min(s.best_d, t2 - t1);
        s.sum_f += delta_time;
    }
    s.frame++;
    if (s.frame < frames + 10 && (s.sum_f < 5000000 || s.frame < 20)) return;   // slow ones stop after five seconds
    frames = s.frame - 10;
    demo_speed_note(s, mode + ", " + string(n) + ", " + string_format(s.best_u / 1000, 1, 3) + ", " + string_format(s.best_d / 1000, 1, 3) + ", " + string_format(s.sum_u / frames / 1000, 1, 3) + ", " + string_format(s.sum_d / frames / 1000, 1, 3) + ", " + string_format(s.sum_f / frames / 1000, 1, 3) + ", " + string(calls));
    s.frame = 0;
    s.sum_u = 0;
    s.sum_d = 0;
    s.best_u = infinity;
    s.best_d = infinity;
    s.sum_f = 0;
    s.at++;
    if (s.at < array_length(s.rows)) return;
    s.done = true;
    demo_speed_note(s, "RESULT=DONE");
    if (test_web()) test_save_text("skelplayer_log.txt", string_join_ext("\n", s.lines) + "\n");
}
