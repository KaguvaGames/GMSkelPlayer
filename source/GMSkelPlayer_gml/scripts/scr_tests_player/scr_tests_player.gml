// The self-test, second part: the library itself, with the demo character and small skeletons made here.

function test_kip(skin = undefined) {
    return skelplayer_create(global.demo.sk, 0, 0, skin ?? ["outfit/explorer", "hat/explorer"]);
}

/// The largest difference between the bones of two characters. Bones that swing are left out when `still` is true.
function test_apart(a, b, still = false) {
    var worst = 0, i, k, v, below, n = a.skeleton.bone_count, skip = array_create(n, false);
    if (still) for (i = 0; i < array_length(a.skeleton.con); i++) if (a.skeleton.con[i].type == __SKP_CON_PHYSICS) {
        below = a.skeleton.bone_below[a.skeleton.con[i].bone];
        for (k = 0; k < array_length(below); k++) {
            v = below[k];
            skip[v] = true;
        }
    }
    for (i = 0; i < n; i++) if (!skip[i]) for (k = i * 6; k < i * 6 + 6; k++) worst = max(worst, abs(a.wm[k] - b.wm[k]));
    return worst;
}

/// The same character saved in the formats 3.8, 4.2 and 4.3 moves the same.
function test_formats(unused) {
    if (!file_exists("ref/kip38.json")) {
        test_log("     (not in this build)");
        return;
    }
    var names = ["ref/kip38.json", "ref/kip42.json", "ref/kip43.json"], i, k, anims = ["walk", "jump", "aim"], base, ch2, sk;
    for (i = 0; i < 3; i++) {
        sk = __skelplayer_parse(__skelplayer_file(names[i]));
        if (!test_ok(sk != undefined, names[i] + ": " + skelplayer_get_error())) continue;
        test_log("     " + names[i] + " is " + skelplayer_get_format(sk) + ", warnings " + string(__skelplayer_global().warnings));
        for (k = 0; k < 3; k++) {
            base = test_kip("outfit/explorer");
            ch2 = skelplayer_create(sk, 0, 0, "outfit/explorer");
            skelplayer_play(base, anims[k], true, 0);
            skelplayer_play(ch2, anims[k], true, 0);
            repeat (25) {
                skelplayer_update(base, 1 / 60);
                skelplayer_update(ch2, 1 / 60);
            }
            test_near(test_apart(base, ch2, true), 0, names[i] + " " + anims[k], 0.02);
        }
    }
}

function test_refused(json, atlas, part) {
    var sk = undefined;
    try {
        sk = skelplayer_load_string(json, atlas, global.demo.sk.pages[0].sprite);
    }
    catch (e) {
        test_ok(false, "an error escaped: " + string(is_struct(e) ? e.message : e));
        return;
    }
    test_ok(sk == undefined, "should be refused: " + part);
    test_ok(string_pos(part, skelplayer_get_error()) > 0, "the reason should have '" + part + "': " + skelplayer_get_error());
}

function test_broken(unused) {
    var json = __skelplayer_file("kip.json"), atlas = __skelplayer_file("kip.atlas"), page = global.demo.sk.pages[0].sprite, n = string_length(json), i, sk, ch, refused = 0, cut;
    test_ok(skelplayer_load("nothing.json") == undefined && string_pos("no file", skelplayer_get_error()) > 0, "a missing file: " + skelplayer_get_error());
    test_refused("", atlas, "empty");
    test_refused("hello", atlas, "JSON");
    test_refused("[1,2]", atlas, "skeleton");
    test_refused("{}", atlas, "skeleton");
    test_refused(string_replace(json, "\"4.2.0\"", "\"2.1.27\""), atlas, "2.1.27");
    test_refused(string_replace(json, "\"4.2.0\"", "\"4.9.0\""), atlas, "4.9.0");
    test_refused(string_replace(json, "\"4.2.0\"", "\"soon\""), atlas, "soon");
    test_refused(string_replace(json, "\"parent\":\"hip\"", "\"parent\":\"hop\""), atlas, "parent");
    test_refused(string_replace(json, "\"target\":\"foot_f\"", "\"target\":\"feet\""), atlas, "feet");
    test_refused(json, "", "atlas");
    test_refused(json, "size: 3,3", "atlas");
    test_refused(json, string_replace(atlas, "bounds: ", "bounds: x"), "number");
    for (i = 1; i <= 12; i++) {
        sk = skelplayer_load_string(string_copy(json, 1, floor(n * i / 13)), atlas, page);
        test_ok(sk == undefined, "a file cut off at " + string(i) + "/13");
    }
    // Damaged numbers and letters: refused, or played without an error.
    random_set_seed(7);
    repeat (test_web() ? 12 : 40) {
        cut = json;
        repeat (3) {
            i = irandom_range(20, n - 20);
            cut = string_copy(cut, 1, i) + string_char_at("0-19{]xe,", irandom_range(1, 9)) + string_copy(cut, i + 2, n - i);
        }
        try {
            sk = skelplayer_load_string(cut, atlas, page);
            if (sk == undefined) refused++;
            else {
                ch = skelplayer_create(sk, 0, 0, "outfit/knight");
                skelplayer_play(ch, "walk");
                repeat (3) skelplayer_update(ch, 0.1);
                skelplayer_get_bounds(ch);
            }
            test_ok(true, "");
        }
        catch (e) {
            test_ok(false, "a damaged file stopped the player: " + string(is_struct(e) ? e.message : e));
        }
    }
    test_log("     of the damaged files " + string(refused) + " were refused, the others played");
    // Wrong calls give false or nothing, never an error.
    test_ok(skelplayer_create(undefined, 0, 0) == undefined, "a character without a skeleton");
    test_ok(!skelplayer_play(undefined, "walk"), "playing on nothing");
    skelplayer_update(undefined, 1);
    skelplayer_draw(undefined);
    skelplayer_free(undefined);
    skelplayer_destroy(undefined);
    test_ok(skelplayer_hit_point(undefined, 0, 0) == "", "a hit on nothing");
    ch = test_kip();
    test_ok(!skelplayer_play(ch, "fly") && string_pos("fly", skelplayer_get_error()) > 0, "an unknown animation");
    test_ok(!skelplayer_play(ch, "walk", true, 0, -1), "track -1");
    test_ok(!skelplayer_set_skin(ch, "outfit/king"), "an unknown skin");
    test_ok(!skelplayer_bone_set_angle(ch, "wing", 0), "an unknown bone");
    test_ok(!skelplayer_machine_start(ch, "nobody"), "an unknown machine");
    test_ok(!skelplayer_machine_set(ch, "speed", 1), "an input without a machine");
    test_ok(skelplayer_machine_start(ch), "the machine: " + skelplayer_get_error());
    test_ok(!skelplayer_machine_set(ch, "speed", "fast") && !skelplayer_machine_fire(ch, "speed"), "a wrong value for an input");
    skelplayer_destroy(ch);
    skelplayer_update(ch, 1);
    skelplayer_draw(ch);
    test_ok(skelplayer_get_bounds(ch) == undefined, "a destroyed character");
}

function test_loading(unused) {
    var sk = global.demo.sk, json = buffer_load("kip.json"), atlas = buffer_load("kip.atlas"), b;
    b = skelplayer_load_buffer(json, atlas, sk.pages[0].sprite);
    test_ok(b != undefined && skelplayer_is_ready(b), "from buffers: " + skelplayer_get_error());
    buffer_delete(json);
    buffer_delete(atlas);
    test_ok(array_length(skelplayer_get_warnings(sk)) == 0, "warnings " + string(skelplayer_get_warnings(sk)));
    test_ok(array_length(skelplayer_get_animations(sk)) == 8, "animations " + string(skelplayer_get_animations(sk)));
    test_ok(array_length(skelplayer_get_bones(sk)) == 25 && array_length(skelplayer_get_slots(sk)) == 32, "lists of bones and slots");
    test_ok(array_contains(skelplayer_get_skins(sk), "outfit/knight"), "skins " + string(skelplayer_get_skins(sk)));
    test_ok(array_equals(skelplayer_get_machines(sk), ["hero"]) && array_contains(skelplayer_get_events(sk), "step"), "machines and events");
    test_ok(array_contains(skelplayer_get_attachments(sk, "blaster"), "blaster"), "attachments of a slot");
    test_near(skelplayer_get_duration(sk, "walk"), 0.8, "length of walk");
    test_ok(skelplayer_get_duration(sk, "fly") == -1 && skelplayer_get_format(sk) == "4.2.0", "unknown length, format");
    skelplayer_free(b);
    test_ok(!skelplayer_is_ready(b) && sprite_exists(sk.pages[0].sprite), "freeing keeps sprites that were passed in");
}

/// The same time in steps of 1/30, 1/60 and 1/120 gives the same pose, fades and queues included.
function test_steps(unused) {
    var rates = [30, 60, 120], made = [], i, ch;
    for (i = 0; i < 3; i++) {
        ch = test_kip();
        ch.heard = 0;
        skelplayer_on(ch, "event", function(c, e) { c.heard++; });
        skelplayer_play(ch, "walk", true, 0);
        repeat (rates[i] div 2) skelplayer_update(ch, 1 / rates[i]);
        skelplayer_play(ch, "run", true, 0.3);
        skelplayer_play_once(ch, "shoot", 1);
        repeat (rates[i] div 10) skelplayer_update(ch, 1 / rates[i]);
        skelplayer_queue(ch, "idle", true, 0.2, 0);
        repeat (rates[i]) skelplayer_update(ch, 1 / rates[i]);
        array_push(made, ch);
    }
    for (i = 1; i < 3; i++) {
        test_near(test_apart(made[0], made[i], true), 0, "pose at " + string(rates[i]) + " fps", 0.01);
        test_ok(made[0].heard == made[i].heard && made[0].heard > 2, "events at " + string(rates[i]) + " fps: " + string(made[i].heard) + ", at 30: " + string(made[0].heard));
        test_near(test_apart(made[0], made[i]), 0, "pose with the swinging bones at " + string(rates[i]) + " fps", 2);
    }
    made = [];
    for (i = 0; i < 3; i++) {
        ch = test_kip();
        skelplayer_machine_start(ch);
        skelplayer_machine_set(ch, "speed", 1.5);
        repeat (rates[i] * 2) skelplayer_update(ch, 1 / rates[i]);
        array_push(made, ch);
    }
    test_log("     machine: largest difference between 30 and 120 fps " + string(test_apart(made[0], made[2], true)) + " pixels (a state starts on a step)");
    test_near(test_apart(made[0], made[2], true), 0, "machine at 120 fps", 12);
    // Time without a pose ends in the same place.
    var a = test_kip(), b = test_kip();
    skelplayer_play(a, "run");
    skelplayer_play(b, "run");
    repeat (10) skelplayer_update(a, 0.05);
    repeat (9) skelplayer_update(b, 0.05, false);
    skelplayer_update(b, 0.05);
    test_near(test_apart(a, b, true), 0, "steps without a pose", 0.001);
}

function test_tracks(unused) {
    var ch = test_kip(), b = test_kip();
    skelplayer_play(ch, "walk");
    skelplayer_update(ch, 0.3);
    skelplayer_play(ch, "walk");
    skelplayer_update(ch, 0.1);
    test_near(skelplayer_get_time(ch), 0.4, "asking for the same loop again goes on");
    skelplayer_play(ch, "walk", true, 0, 0, true);
    skelplayer_update(ch, 0.1);
    test_near(skelplayer_get_time(ch), 0.1, "restart");
    skelplayer_set_speed(ch, 2);
    skelplayer_update(ch, 0.1);
    test_near(skelplayer_get_time(ch), 0.3, "speed 2");
    skelplayer_set_speed(ch, 1);
    skelplayer_play(ch, "jump", false, 0.1);
    skelplayer_queue(ch, "idle");
    skelplayer_update(ch, 0.5);
    test_ok(skelplayer_get_animation(ch) == "jump" && !skelplayer_is_finished(ch), "jumping");
    skelplayer_update(ch, 1);
    test_ok(skelplayer_get_animation(ch) == "idle", "idle follows the jump");
    skelplayer_play_once(ch, "shoot", 1);
    skelplayer_update(ch, 0.05);
    test_ok(skelplayer_get_animation(ch, 1) == "shoot" && skelplayer_get_attachment(ch, "blaster") == "blaster", "shooting on track 1");
    repeat (20) skelplayer_update(ch, 0.05);
    test_ok(skelplayer_get_animation(ch, 1) == "" && skelplayer_get_attachment(ch, "blaster") == "", "track 1 is free again");
    skelplayer_play(ch, "aim", true, 0, 1);
    skelplayer_stop(ch, 1, 0.2);
    skelplayer_update(ch, 0.1);
    test_ok(skelplayer_get_animation(ch, 1) == "aim", "fading out");
    skelplayer_update(ch, 0.15);
    test_ok(skelplayer_get_animation(ch, 1) == "", "faded out");
    // A track of strength 0 changes nothing.
    skelplayer_play(b, "walk", true, 0);
    skelplayer_update(b, 0.2);
    ch = test_kip();
    skelplayer_play(ch, "walk", true, 0);
    skelplayer_play(ch, "wave", true, 0, 1);
    skelplayer_set_track_alpha(ch, 1, 0);
    skelplayer_update(ch, 0.2);
    test_near(test_apart(ch, b, true), 0, "strength 0");
    skelplayer_stop(ch);
    skelplayer_update(ch, 0.1);
    skelplayer_stop(b);
    skelplayer_update(b, 0.1);
    test_near(test_apart(ch, b, true), 0, "nothing playing is the setup pose");
    skelplayer_play(ch, "run", true, 0);
    skelplayer_set_time(ch, 0.25);
    skelplayer_update(ch, 0);
    test_near(skelplayer_get_time(ch), 0.25, "jumping to a time");
}

function test_callbacks(unused) {
    var ch = test_kip(), kinds = ["event", "start", "complete", "end"], i;
    var f = function(c, e) { array_push(c.heard, e.name); };
    ch.heard = [];
    for (i = 0; i < 4; i++) skelplayer_on(ch, kinds[i], f);
    skelplayer_play(ch, "walk", true, 0);
    skelplayer_update(ch, 2);   // two and a half rounds in one step: nothing is lost
    test_ok(array_equals(ch.heard, ["walk", "step", "step", "walk", "step", "step", "walk", "step"]), "one long step: " + string(ch.heard));
    ch.heard = [];
    skelplayer_play(ch, "idle", true, 0);
    skelplayer_update(ch, 0.01);
    test_ok(array_equals(ch.heard, ["walk", "idle"]), "changing: " + string(ch.heard));
    skelplayer_on(ch, "start", undefined);
    ch.heard = [];
    skelplayer_play(ch, "run", true, 0);
    skelplayer_update(ch, 0.01);
    test_ok(array_equals(ch.heard, ["idle"]), "a callback taken away: " + string(ch.heard));
    // Calls from inside a callback.
    ch = test_kip();
    skelplayer_on(ch, "complete", function(c, e) { skelplayer_play(c, "idle", true, 0); });
    skelplayer_play(ch, "jump", false, 0);
    skelplayer_update(ch, 5);
    test_ok(skelplayer_get_animation(ch) == "idle", "playing from a callback");
    skelplayer_on(ch, "event", function(c, e) { skelplayer_destroy(c); });
    skelplayer_play(ch, "walk", true, 0);
    skelplayer_update(ch, 3);
    test_ok(!skelplayer_play(ch, "walk"), "destroyed from a callback");
}

function test_skins(unused) {
    var ch = test_kip(), sk = global.demo.sk, a, b;
    a = __skelplayer_shown(ch, __skelplayer_find(sk.slot_index, "torso"));
    test_ok(skelplayer_set_skin(ch, ["outfit/knight", "hat/none"]), "two skins");
    b = __skelplayer_shown(ch, __skelplayer_find(sk.slot_index, "torso"));
    test_ok(a != undefined && b != undefined && a.image != b.image, "another torso");
    test_ok(__skelplayer_shown(ch, __skelplayer_find(sk.slot_index, "hat")) == undefined, "no hat");
    skelplayer_play(ch, "walk");
    skelplayer_update(ch, 0.1);
    test_ok(skelplayer_set_attachment(ch, "blaster", "blaster"), "showing the blaster");
    skelplayer_update(ch, 0.1);
    test_ok(skelplayer_get_attachment(ch, "blaster") == "blaster", "the blaster stays");
    skelplayer_clear_attachment(ch, "blaster");
    skelplayer_update(ch, 0.1);
    test_ok(skelplayer_get_attachment(ch, "blaster") == "", "the blaster is gone");
    test_ok(!skelplayer_set_attachment(ch, "blaster", "sword"), "an unknown attachment");
    skelplayer_set_slot_colour(ch, "head", c_red, 0.5);
    skelplayer_update(ch, 0.1);
    var s = __skelplayer_find(sk.slot_index, "head") * 4;
    test_ok(abs(ch.col[s] - 1) < 0.01 && ch.col[s + 1] < 0.01 && abs(ch.col[s + 3] - 0.5) < 0.01, "a red head");
    skelplayer_set_slot_colour(ch, "head", c_white);
    skelplayer_update(ch, 0.1);
    test_near(ch.col[s + 1], 1, "the colour is back");
}

function test_bones(unused) {
    var ch = test_kip(), i, p, sizes = [[1, 1, 0], [-1, 1, 0], [0.5, 0.5, 30], [-2, 1.5, 200]], tip, d;
    skelplayer_play(ch, "idle");
    for (i = 0; i < 4; i++) {
        ch.x = 400;
        ch.y = 500;
        ch.xscale = sizes[i][0];
        ch.yscale = sizes[i][1];
        ch.angle = sizes[i][2];
        var at = " at scale " + string(sizes[i]);
        skelplayer_bone_release(ch);
        skelplayer_bone_set_position(ch, "aim", 610, 320);
        skelplayer_update(ch, 0.02);
        p = skelplayer_bone_get_position(ch, "aim");
        test_near(point_distance(p[0], p[1], 610, 320), 0, "a bone held at a place" + at, 0.01);
        skelplayer_bone_set_angle(ch, "head", 70);
        skelplayer_update(ch, 0.02);
        test_near(angle_difference(skelplayer_bone_get_angle(ch, "head"), 70), 0, "a bone turned to 70" + at, 0.01);
        skelplayer_bone_look_at(ch, "head", 900, 100);
        skelplayer_update(ch, 0.02);
        p = skelplayer_bone_get_position(ch, "head");
        test_near(angle_difference(skelplayer_bone_get_angle(ch, "head"), point_direction(p[0], p[1], 900, 100)), 0, "a bone that looks at a place" + at, 0.01);
    }
    // IK: the ankle goes where the target is.
    ch = test_kip();
    ch.x = 400;
    ch.y = 500;
    p = skelplayer_bone_get_position(ch, "foot_f");
    skelplayer_bone_set_position(ch, "foot_f", p[0] + 25, p[1] - 30);
    skelplayer_update(ch, 0.02);
    d = ch.skeleton.bone_length[__skelplayer_find(ch.skeleton.bone_index, "shin_f")];
    tip = skelplayer_bone_get_position(ch, "shin_f", d, 0);
    test_near(point_distance(tip[0], tip[1], p[0] + 25, p[1] - 30), 0, "the leg reaches its target", 0.1);
    skelplayer_bone_release(ch);
    skelplayer_update(ch, 0);
    var plain = skelplayer_bone_get_angle(ch, "torso");
    skelplayer_bone_adjust(ch, "torso", 20);
    skelplayer_update(ch, 0);
    test_near(angle_difference(skelplayer_bone_get_angle(ch, "torso"), plain), 20, "20 degrees more", 0.01);
    // An instance on a bone, and one that is destroyed.
    var o = instance_create_depth(0, 0, 0, obj_marker);
    test_ok(skelplayer_attach_instance(ch, "hand_f", o, 10), "attaching an instance");
    ch.x = 800;
    skelplayer_update(ch, 0.1);
    p = skelplayer_bone_get_position(ch, "hand_f", 10);
    test_near(point_distance(o.x, o.y, p[0], p[1]), 0, "the instance is on the hand", 0.01);
    instance_destroy(o);
    skelplayer_update(ch, 0.1);
    skelplayer_update(ch, 0.1);
    test_ok(array_length(ch.pinned) == 0, "a destroyed instance is let go");
    // Walking through the room swings the scarf, a jump with a reset does not.
    var a = test_kip(), b = test_kip(), w = __skelplayer_find(a.skeleton.bone_index, "scarf3") * 6, far = 0;
    repeat (90) {
        skelplayer_update(a, 1 / 60);
        skelplayer_update(b, 1 / 60);
    }
    repeat (20) {
        b.x += 8;
        skelplayer_update(a, 1 / 60);
        skelplayer_update(b, 1 / 60);
        far = max(far, point_distance(a.wm[w + 4], a.wm[w + 5], b.wm[w + 4], b.wm[w + 5]));
    }
    test_ok(far > 3 && far < 80, "the scarf swings when walking: " + string(far));
    b = test_kip();
    repeat (90) skelplayer_update(b, 1 / 60);
    var bx = b.wm[w + 4], by = b.wm[w + 5];
    b.x += 5000;
    skelplayer_physics_reset(b);
    skelplayer_update(b, 1 / 60);
    far = point_distance(bx, by, b.wm[w + 4], b.wm[w + 5]);
    test_ok(far < 60, "a jump with a reset: " + string(far));
}

function test_shapes(unused) {
    var ch = test_kip(), box, cx = 0, cy = 0;
    ch.x = 300;
    ch.y = 600;
    ch.xscale = -1.5;
    ch.yscale = 1.5;
    ch.angle = 10;
    skelplayer_play(ch, "idle");
    skelplayer_update(ch, 0.1);
    var p = skelplayer_get_shape(ch, "box_body"), n, i;
    if (!test_ok(p != undefined, "the shape of the body")) return;
    n = array_length(p) div 2;
    for (i = 0; i < n; i++) {
        cx += p[i * 2] / n;
        cy += p[i * 2 + 1] / n;
    }
    test_ok(skelplayer_hit_point(ch, cx, cy) == "body", "a point in the body: " + skelplayer_hit_point(ch, cx, cy));
    test_ok(skelplayer_hit_point(ch, cx, cy, "box_head") == "", "not in the head");
    test_ok(skelplayer_hit_point(ch, cx + 400, cy) == "", "a point beside it");
    test_ok(skelplayer_hit_line(ch, cx - 500, cy, cx + 500, cy + 4) == "body", "a line through the body");
    test_ok(skelplayer_hit_line(ch, cx - 500, cy - 900, cx + 500, cy - 900) == "", "a line over it");
    test_ok(skelplayer_hit_circle(ch, p[0], p[1], 3) == "body" && skelplayer_hit_circle(ch, cx + 500, cy, 50) == "", "circles");
    box = skelplayer_get_bounds(ch);
    test_ok(box != undefined && box.left < cx && box.right > cx && box.top < cy && box.bottom > cy && box.bottom - box.top > 300 && box.bottom - box.top < 600, "bounds " + string(box));
    test_ok(skelplayer_point_in_slot(ch, "torso", cx, cy), "the torso covers the middle of the body");
    test_ok(skelplayer_slot_at(ch, cx, cy) != "" && skelplayer_slot_at(ch, cx + 500, cy) == "", "the slot at a place");
    test_ok(skelplayer_get_shape(ch, "torso") == undefined, "a drawing has no shape to ask for");
}

// ---- pictures -----------------------------------------------------------------------------------------

/// The average and largest difference between the pixels of two surfaces, 0 to 255.
function test_compare(a, b) {
    var w = surface_get_width(a), h = surface_get_height(a), n = w * h * 4, i, sum = 0, most = 0, d, step = test_web() ? 12 : 4;
    var ba = buffer_create(n, buffer_fixed, 1), bb = buffer_create(n, buffer_fixed, 1);
    buffer_get_surface(ba, a, 0);
    buffer_get_surface(bb, b, 0);
    for (i = 0; i < n; i += step) {
        d = abs(buffer_peek(ba, i, buffer_u8) - buffer_peek(bb, i, buffer_u8));
        sum += d;
        most = max(most, d);
    }
    buffer_delete(ba);
    buffer_delete(bb);
    return [sum / (n / step), most];
}

function test_paper(w, h) {
    var s = surface_create(w, h);
    surface_set_target(s);
    draw_clear(DEMO_SKY);
    return s;
}

function test_pictures(unused) {
    var sk = global.demo.sk, poses = [["idle", 0.01, "explorer"], ["walk", 1.2, "knight"], ["run", 1.2, "pajama"], ["jump", 0.45, "explorer"], ["wave", 0.6, "knight"], ["shoot", 0.06, "pajama"], ["hurt", 0.1, "explorer"], ["aim", 0.5, "knight"]];
    var s = test_paper(1360, 860), i, ch, w, calls;
    skelplayer_batch_begin();
    for (i = 0; i < 8; i++) {
        w = poses[i][2];
        ch = skelplayer_create(sk, (i mod 4) * 340 + 153, (i div 4) * 430 + 400, ["outfit/" + w, "hat/" + w]);
        ch.xscale = 1.15;
        ch.yscale = 1.15;
        skelplayer_play(ch, poses[i][0], true, 0);
        repeat (round(poses[i][1] * 60) + 1) skelplayer_update(ch, 1 / 60);
        skelplayer_batch_add(ch);
    }
    calls = skelplayer_batch_end();
    surface_reset_target();
    test_save_surface(s, "poses");
    surface_free(s);
    test_ok(calls <= 4, "eight characters in " + string(calls) + " draw calls");

    // One at a time, in a batch, recorded, and with a shader of the game: the same picture.
    var a, b, gap, clip = skelplayer_clip_create(sk, "walk", ["outfit/knight", "hat/knight"]);
    if (test_ok(clip != undefined, "recording: " + skelplayer_get_error())) {
        ch = skelplayer_create(sk, 0, 0, ["outfit/knight", "hat/knight"]);
        skelplayer_play(ch, "walk", true, 0);
        repeat (clip.count + 10) skelplayer_update(ch, clip.duration / clip.count);
        ch.x = 150;
        ch.y = 380;
        ch.colour = make_colour_rgb(255, 200, 160);
        a = test_paper(300, 420);
        skelplayer_draw(ch);
        surface_reset_target();
        b = test_paper(300, 420);
        skelplayer_batch_begin();
        skelplayer_batch_add(ch);
        skelplayer_batch_end();
        surface_reset_target();
        gap = test_compare(a, b);
        test_ok(gap[1] == 0, "alone and in a batch: " + string(gap));
        surface_free(b);
        b = test_paper(300, 420);
        skelplayer_clip_draw(clip, 10.5 / clip.rate, 150, 380, 1, 1, 0, ch.colour);
        surface_reset_target();
        gap = test_compare(a, b);
        test_ok(gap[0] < 0.6, "recorded: " + string(gap));
        test_log("     live against recorded, average and largest difference of a pixel: " + string(gap));
        test_save_surface(a, "live");
        test_save_surface(b, "recorded");
        surface_free(b);
        b = test_paper(300, 420);
        shader_set(shd_plain);
        skelplayer_draw(ch);
        test_ok(shader_current() == shd_plain, "the game's shader stays set");
        shader_reset();
        surface_reset_target();
        gap = test_compare(a, b);
        test_ok(gap[0] < 0.6, "with a shader of the game: " + string(gap));
        surface_free(b);
        // A clip recorded for a shader of the game, and what happens when the two don't fit.
        var mine = skelplayer_clip_create(sk, "walk", ["outfit/knight", "hat/knight"], 30, true);
        surface_free(a);
        a = test_paper(300, 420);
        skelplayer_clip_draw(clip, 0.3, 150, 380);
        surface_reset_target();
        b = test_paper(300, 420);
        shader_set(shd_plain);
        skelplayer_clip_draw(mine, 0.3, 150, 380);
        skelplayer_clip_draw(clip, 0.3, 150, 380);
        test_ok(string_pos("without own_shader", skelplayer_get_error()) > 0, "a clip for the player's shader is refused under another one");
        shader_reset();
        skelplayer_clip_draw(mine, 0.3, 250, 380);
        test_ok(string_pos("with own_shader", skelplayer_get_error()) > 0, "a clip for a shader of the game is refused without one");
        surface_reset_target();
        gap = test_compare(a, b);
        test_ok(gap[0] < 0.6, "a clip with a shader of the game: " + string(gap));
        surface_free(b);
        skelplayer_clip_free(mine);
        surface_free(a);
        skelplayer_clip_free(clip);
        skelplayer_clip_draw(clip, 0, 0, 0);
    }
    // Flipped, turned and half transparent, with a sprite in the hand, and with the bones drawn over it.
    s = test_paper(1000, 420);
    for (i = 0; i < 4; i++) {
        ch = skelplayer_create(sk, 125 + i * 250, 380, ["outfit/explorer", "hat/explorer"]);
        skelplayer_play(ch, "walk");
        skelplayer_update(ch, 0.2);
        if (i == 0) ch.xscale = -1;
        if (i == 1) {
            ch.angle = 90;
            ch.y = 220;
            ch.x += 100;
            ch.alpha = 0.5;
        }
        if (i == 2) skelplayer_attach_sprite(ch, "hand_b", test_balloon());
        skelplayer_draw(ch);
        if (i == 3) skelplayer_draw_debug(ch);
    }
    surface_reset_target();
    test_save_surface(s, "placed");
    surface_free(s);
    test_blend();
}

/// Blend modes, masks and two-colour tint on a small skeleton made here.
function test_blend() {
    var page = surface_create(64, 64), i, sk, ch, s, px;
    surface_set_target(page);
    draw_clear_alpha(c_white, 1);
    surface_reset_target();
    var spr = sprite_create_from_surface(page, 0, 0, 64, 64, false, false, 0, 0), modes = ["normal", "additive", "multiply", "screen"], slots = "", atts = "", bones = "{\"name\":\"root\"}";
    surface_free(page);
    for (i = 0; i < 4; i++) {
        slots += "{\"name\":\"s" + string(i) + "\",\"bone\":\"b" + string(i) + "\",\"attachment\":\"box\",\"blend\":\"" + modes[i] + "\",\"color\":\"804020ff\",\"dark\":\"000040\"},";
        atts += "\"s" + string(i) + "\":{\"box\":{\"width\":80,\"height\":80}},";
    }
    slots += "{\"name\":\"mask\",\"bone\":\"b4\",\"attachment\":\"mask\"},{\"name\":\"s4\",\"bone\":\"b4\",\"attachment\":\"box\"},{\"name\":\"imask\",\"bone\":\"b5\",\"attachment\":\"mask\"},{\"name\":\"s5\",\"bone\":\"b5\",\"attachment\":\"box\"}";
    atts += "\"mask\":{\"mask\":{\"type\":\"clipping\",\"end\":\"s4\",\"vertexCount\":5,\"vertices\":[-30,-40,40,-40,0,0,40,40,-30,40]}},\"s4\":{\"box\":{\"width\":80,\"height\":80}},";
    atts += "\"imask\":{\"mask\":{\"type\":\"clipping\",\"inverse\":true,\"vertexCount\":4,\"vertices\":[-20,-20,20,-20,20,20,-20,20]}},\"s5\":{\"box\":{\"width\":80,\"height\":80}}";
    for (i = 0; i < 6; i++) bones += ",{\"name\":\"b" + string(i) + "\",\"parent\":\"root\",\"x\":" + string(50 + i * 100) + ",\"y\":50}";
    sk = skelplayer_load_string("{\"skeleton\":{\"spine\":\"4.2.0\"},\"bones\":[" + bones + "],\"slots\":[" + slots + "],\"skins\":[{\"name\":\"default\",\"attachments\":{" + atts + "}}],\"animations\":{}}",
        "p.png\nsize: 64, 64\nbox\nbounds: 0, 0, 64, 64\n", spr);
    if (!test_ok(sk != undefined, "the small skeleton: " + skelplayer_get_error())) return;
    ch = skelplayer_create(sk, 0, 100);
    s = surface_create(600, 100);
    surface_set_target(s);
    draw_clear(make_colour_rgb(100, 100, 100));
    skelplayer_draw(ch);
    surface_reset_target();
    test_save_surface(s, "blend");
    // The tint is (128, 64, 32) on grey 100: as it is, added, multiplied, screened. Then a hollow mask, and one turned inside out.
    var expect = [[50, 128, 64, 32], [150, 228, 164, 132], [250, 50, 25, 13], [350, 178, 139, 119], [415, 100, 100, 100], [425, 255, 255, 255], [440, 255, 255, 255], [480, 100, 100, 100], [515, 255, 255, 255], [550, 100, 100, 100]];
    for (i = 0; i < array_length(expect); i++) {
        px = surface_getpixel(s, expect[i][0], 50);
        test_ok(abs(colour_get_red(px) - expect[i][1]) <= 2 && abs(colour_get_green(px) - expect[i][2]) <= 2 && abs(colour_get_blue(px) - expect[i][3]) <= 2,
            "pixel " + string(expect[i][0]) + ": " + string(colour_get_red(px)) + " " + string(colour_get_green(px)) + " " + string(colour_get_blue(px)) + ", expected " + string(expect[i]));
    }
    surface_free(s);
    skelplayer_free(sk);
    sprite_delete(spr);
}

function test_freeing(unused) {
    var first = -1, last = -1, i, sk, ch, clip, s;
    for (i = 0; i < (test_web() ? 5 : 30); i++) {
        sk = skelplayer_load("kip.json");
        if (!test_ok(sk != undefined, "loading again: " + skelplayer_get_error())) return;
        s = sk.own[0];
        if (i == 0) first = s;
        last = s;
        ch = skelplayer_create(sk, 0, 0);
        skelplayer_play(ch, "walk");
        skelplayer_update(ch, 0.1);
        if (skelplayer_is_ready(sk)) {
            clip = skelplayer_clip_create(sk, "shoot", undefined, 10);
            skelplayer_clip_free(clip);
        }
        skelplayer_free(sk);
        skelplayer_update(ch, 0.1);
        skelplayer_draw(ch);
        test_ok(!sprite_exists(s), "the page is gone");
    }
    if (!test_web()) test_log("     sprite numbers of 30 loads: " + string(first) + " to " + string(last));
}

// ---- pictures of the demo -------------------------------------------------------------------------------

/// Goes through the demo by itself and saves a picture of each page.
function test_demo_shots() {
    static frame = 0;
    var d = global.demo, plan = ["Kraken", "Gallery", "Range", "Crowd", "Crowd", "Walker", "Deep sea"], n = array_length(plan), page = min(n - 1, frame div 90), f = frame mod 90;
    demo_screen();
    d.page = plan[page];
    d.mx = d.w * 0.5;
    d.my = d.h * 0.42;
    d.pressed = false;
    d.held = page == 2 && f > 40;
    if (page == 1 && f == 20 && d.gallery != undefined) {
        d.gallery.aim = true;
        skelplayer_play(d.gallery.ch, "walk");
        skelplayer_play(d.gallery.ch, "aim", true, 0.2, 1);
    }
    if (page == 4 && d.crowd != undefined) d.crowd.count = 500;
    demo_draw();
    global.shot = f == 80 && frame < n * 90 ? page + 1 : 0;
    frame++;
    if (frame >= n * 90 + 5 && os_browser == browser_not_a_browser) game_end();
}

/// A small balloon for the picture test
function test_balloon() {
    var s = surface_create(64, 128);
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_inv_src_alpha, bm_one, bm_inv_src_alpha);
    draw_set_alpha(1);
    draw_set_colour(make_colour_rgb(43, 31, 51));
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
