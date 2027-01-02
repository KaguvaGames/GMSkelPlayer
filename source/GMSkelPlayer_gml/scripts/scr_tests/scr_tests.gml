// The self-test of GMSkelPlayer. It runs with SKELPLAYER_RUN=autotest, the argument -autotest, or ?autotest=1 in a browser.
// The log (skelplayer_log.txt) and pictures are left in the save folder; in a browser they are sent to the test server.

function test_web() {
    return os_browser != browser_not_a_browser;
}

function test_log(line) {
    array_push(global.test.lines, line);
    show_debug_message("[skelplayer] " + line);
    if (test_web()) return;
    var f = file_text_open_append("skelplayer_log.txt");   // at once: a crash must not take the log with it
    file_text_write_string(f, line);
    file_text_writeln(f);
    file_text_close(f);
}

function test_ok(good, what) {
    if (good) {
        global.test.pass++;
        return true;
    }
    global.test.fail++;
    if (global.test.fail <= 60) test_log("FAIL " + what);
    return false;
}

function test_near(a, b, what, room_for = 0.001) {
    return test_ok(is_numeric(a) && is_numeric(b) && abs(a - b) <= room_for, what + ": " + string(a) + ", expected " + string(b));
}

function test_save_text(file, text) {
    if (test_web()) {
        http_request("/save?name=" + file, "POST", ds_map_create(), text);
        return;
    }
    var b = buffer_create(string_byte_length(text) + 1, buffer_grow, 1);
    buffer_write(b, buffer_text, text);
    buffer_save(b, file);
    buffer_delete(b);
}

function test_save_surface(s, name) {
    if (!test_web()) {
        surface_save(s, "skelplayer_" + name + ".png");
        return;
    }
    var w = surface_get_width(s), h = surface_get_height(s), b = buffer_create(w * h * 4, buffer_fixed, 1);
    buffer_get_surface(b, s, 0);
    test_save_text("skelplayer_" + name + "_" + string(w) + "x" + string(h) + ".rgba.b64", buffer_base64_encode(b, 0, w * h * 4));
    buffer_delete(b);
}

/// A number small enough that string() would show 0.
function test_small(v) {
    if (v == 0) return "0";
    var e = 0;
    while (v < 1 && e < 20 && v * 1000000 * 1000000 * 1000000 > 0.000001) {
        v *= 10;
        e++;
    }
    return string(v) + (e ? "e-" + string(e) : "");
}

function test_read_json(file) {
    var t = __skelplayer_file(file);
    if (t == undefined) return undefined;
    var v = json_parse(t);
    if (test_web()) __skelplayer_repair(v);
    return v;
}

// ---- the queue ------------------------------------------------------------------------------------

function test_begin() {
    global.test = { lines: [], pass: 0, fail: 0, jobs: [], done: false, quit_in: 30, name: "", wait: 0 };
    if (!test_web() && file_exists("skelplayer_log.txt")) file_delete("skelplayer_log.txt");
    test_log("GMSkelPlayer " + SKELPLAYER_VERSION + ", GameMaker " + GM_runtime_version + (test_web() ? ", browser" : ", os " + string(os_type)) + (code_is_compiled() ? ", compiled" : ""));
    var add = function(name, f, arg = undefined) { array_push(global.test.jobs, { name: name, f: f, arg: arg }); };
    add("shaders", test_shaders);
    add("kip", test_golden, "kip.golden.json");
    if (file_exists("ref/list.json")) {
        var list = test_read_json("ref/list.json");
        for (var i = 0; i < array_length(list); i++) add(list[i], test_golden, "ref/" + list[i] + ".golden.json");
    }
    else test_log("(the official runtime's own files are not in this build)");
    add("other formats", test_formats);
    add("broken files", test_broken);
    add("loading", test_loading);
    add("step length", test_steps);
    add("tracks", test_tracks);
    add("events", test_callbacks);
    add("skins and slots", test_skins);
    add("bones", test_bones);
    add("shapes", test_shapes);
    add("pictures", test_pictures);
    add("freeing", test_freeing);
}

/// A phone's graphics driver can refuse what a computer's takes: the picture is then wrong without any other error.
function test_shaders() {
    var list = [shd_demo_blur, shd_demo_day, shd_demo_deep, shd_demo_land, shd_demo_lit, shd_demo_post, shd_demo_sand, shd_demo_sea, shd_demo_sky, shd_plain, shd_skelplayer];
    for (var i = 0; i < array_length(list); i++) test_ok(shader_is_compiled(list[i]), "the shader " + string(list[i]) + " compiles");
}

/// One test in each Draw event.
function test_draw() {
    var t = global.test;
    if (global.demo.sk != undefined && !skelplayer_is_ready(global.demo.sk) && t.wait < 600) {   // a browser is still loading the picture
        t.wait++;
        return;
    }
    if (t.done) {
        t.quit_in--;
        if (t.quit_in == 0 && !test_web()) game_end();
        return;
    }
    if (array_length(t.jobs)) {
        var j = array_shift(t.jobs);
        t.name = j.name;
        var fails = t.fail, t0 = get_timer();
        try {
            j.f(j.arg);
        }
        catch (e) {
            test_ok(false, j.name + " stopped: " + (is_struct(e) ? string(e.message) + " " + string(e[$ "stacktrace"]) : string(e)));
        }
        test_log((t.fail == fails ? "ok   " : "BAD  ") + j.name + " (" + string((get_timer() - t0) / 1000) + " ms)");
        return;
    }
    t.done = true;
    test_log("passed " + string(t.pass) + ", failed " + string(t.fail));
    test_log("RESULT=" + (t.fail == 0 && t.pass > 0 ? "PASS" : "FAIL"));
    show_debug_message("[skelplayer] autotest done pass=" + string(t.pass) + " fail=" + string(t.fail));
    if (test_web()) test_save_text("skelplayer_log.txt", string_join_ext("\n", t.lines) + "\n");
}

// ---- against the official runtime -----------------------------------------------------------------

/// The difference between two numbers, relative to their size when that is over 1.
function test_gap(a, b) {
    return abs(a - b) / max(1, abs(a), abs(b));
}

/// Compares a character with one recorded frame. Worst differences go into `w`: [matrices, corners, colours, where].
function test_frame(ch, want, w, at) {
    var sk = ch.skeleton, i, k, e, n = array_length(want.world);
    if (n != sk.bone_count * 6) return test_ok(false, at + ": " + string(n) + " bone values");
    for (i = 0; i < n; i++) {
        e = test_gap(ch.wm[i], want.world[i]);
        if (is_nan(e)) e = 1000;
        if (e > w[0]) {
            w[0] = e;
            w[3] = at + " bone " + sk.bone_names[i div 6] + "[" + string(i mod 6) + "] " + string(ch.wm[i]) + " expected " + string(want.world[i]);
        }
    }
    test_ok(array_equals(ch.order, want.drawOrder), at + ": draw order");
    var quads = want[$ "quads"], q = 0, s, att, v = [];
    if (quads == undefined) return true;
    for (i = 0; i < array_length(ch.order); i++) {
        s = ch.order[i];
        att = __skelplayer_shown(ch, s);
        if (att == undefined || att.kind > __SKP_MESH) continue;
        if (q >= array_length(quads)) return test_ok(false, at + ": slot " + sk.slot_names[s] + " should show nothing");
        var d = quads[q], frame = ch.seq[s] < 0 && att.sequence != undefined ? att.sequence.setup : ch.seq[s], image = __skelplayer_frame_name(att, frame);
        q++;
        if (d.slot != s || d.image != image) return test_ok(false, at + ": slot " + string(s) + " shows " + image + ", expected slot " + string(d.slot) + " " + string(d.image));
        __skelplayer_vertices(ch, s, att, v, ch.wm);
        n = array_length(d.positions);
        if (n != att.count * 2) return test_ok(false, at + ": " + image + " has " + string(att.count * 2) + " numbers, expected " + string(n));
        for (k = 0; k < n; k++) w[1] = max(w[1], test_gap(v[k], d.positions[k]));
        for (k = 0; k < 4; k++) w[2] = max(w[2], test_gap(ch.col[s * 4 + k] * att.colour[k], d.color[k]));
    }
    return test_ok(q == array_length(quads), at + ": " + string(q) + " drawings, expected " + string(array_length(quads)));
}

/// Compares two lists of events "track:name@time".
function test_events(got, want, at) {
    var good = array_length(got) == array_length(want);
    for (var i = 0; i < array_length(got) && good; i++) {
        var a = string_split(got[i], "@"), b = string_split(want[i], "@");
        good = a[0] == b[0] && array_length(a) == array_length(b) && (array_length(a) < 2 || abs(real(a[1]) - real(b[1])) < 0.001);
    }
    test_ok(good, at + ": events " + string(got) + ", expected " + string(want));
}

function test_golden(file) {
    var g = test_read_json(file), json, sk, i, worst = [0, 0, 0, ""];
    if (!test_ok(g != undefined, file + " is missing")) return;
    __skelplayer_global().exact = true;
    if (g[$ "skeleton"] != undefined) sk = __skelplayer_read(g.skeleton, file);
    else sk = __skelplayer_parse(__skelplayer_file(string_replace(file, ".golden", "")));
    __skelplayer_global().exact = false;
    if (!test_ok(sk != undefined, file + ": " + skelplayer_get_error())) return;
    var list = __skelplayer_arr(g, "scenarios");
    for (i = 0; i < array_length(list); i++) test_scenario(sk, list[i], worst);
    if (array_length(list)) test_log("     largest difference: bones " + test_small(worst[0]) + ", corners " + test_small(worst[1]) + ", colours " + test_small(worst[2]));
    var limit = string_pos("kip", file) == 1 ? 0.00005 : 0.00001;   // the file of the demo character is rounded to 5 decimals
    test_ok(worst[0] * 1000 < limit * 1000, "bones: " + worst[3]);
    test_ok(worst[1] * 1000 < limit * 1000, "corners differ");
    test_ok(worst[2] * 1000 < limit * 1000, "colours differ");
    if (g[$ "machine"] != undefined) test_golden_machine(sk, g, limit);
}

function test_scenario(sk, sc, worst) {
    var kind = sc.kind, name = __skelplayer_get(sc, "animation", ""), skin = __skelplayer_get(sc, "skin", undefined), steps = 1, every = 1, f = 0, i, at;
    var ch = skelplayer_create(sk, 0, 0, skin);
    ch.heard = [];
    skelplayer_on(ch, "event", function(c, e) { array_push(c.heard, string(e.track) + ":" + e.name + "@" + string_format(e.time, 1, 6)); });
    skelplayer_on(ch, "complete", function(c, e) { array_push(c.heard, string(e.track) + ":complete:" + e.name); });
    switch (kind) {
        case "loop": steps = array_length(sc.frames) * 3; every = 3; break;
        case "mix": steps = 45; every = 2; break;
        case "skin": steps = 20; every = 5; break;
    }
    var names = string_split_ext(name, [">", "+"]);
    if (kind == "loop" || kind == "skin") __skelplayer_play(ch, name, true, 0, 0);
    if (kind == "mix") __skelplayer_play(ch, names[0], true, 0, 0);
    for (i = 1; i <= steps; i++) {
        if (kind == "mix" && i == 12) {
            __skelplayer_play(ch, names[1], true, 0.25, 0);
            __skelplayer_play(ch, names[2], false, 0, 1).alpha = 0.5;
            skelplayer_queue(ch, names[0], true, 0.2, 0, 0.5);
        }
        skelplayer_update(ch, 1 / 30);
        if (i mod every != 0 || f >= array_length(sc.frames)) continue;
        at = kind + " " + name + " frame " + string(f + 1);
        test_frame(ch, sc.frames[f], worst, at);
        test_events(ch.heard, sc.frames[f].events, at);
        ch.heard = [];
        f++;
    }
}

function test_golden_machine(sk, g, limit) {
    var ch = skelplayer_create(sk, 0, 0, __skelplayer_get(g, "machineSkin", undefined)), f, i, worst = [0, 0, 0, ""], op, done, at, steps = g.steps;
    if (!test_ok(skelplayer_machine_start(ch, g.machine), "machine: " + skelplayer_get_error())) return;
    ch.heard = [];
    skelplayer_on(ch, "enter", function(c, e) { array_push(c.heard, "enter " + e.layer_name + "/" + e.state); });
    skelplayer_on(ch, "leave", function(c, e) { array_push(c.heard, "exit " + e.layer_name + "/" + e.state); });
    skelplayer_on(ch, "blend_start", function(c, e) { array_push(c.heard, "start " + e.layer_name + " " + e.state + ">" + e.to); });
    skelplayer_on(ch, "blend_end", function(c, e) { array_push(c.heard, "end " + e.layer_name + " " + e.state + ">" + e.to); });
    skelplayer_on(ch, "event", function(c, e) { array_push(c.heard, "event " + e.layer_name + "/" + e.state + " " + e.name + " " + string(e.int) + " " + string(e.float) + " " + e.text + " " + string(e.loop)); });
    for (f = 0; f < array_length(g.frames); f++) {
        for (i = 0; i < array_length(g.script); i++) {
            op = g.script[i];
            if (op[0] != f) continue;
            switch (op[1]) {
                case "set": done = skelplayer_machine_set(ch, op[2], op[3]); break;
                case "fire": done = skelplayer_machine_fire(ch, op[2]); break;
                case "travel": done = skelplayer_machine_travel(ch, op[2], op[3]); break;
                default: done = skelplayer_machine_set_state(ch, op[2], op[3], array_length(op) > 4 ? op[4] : 0);
            }
            test_ok(done, "machine frame " + string(f) + ": " + string(op));
        }
        skelplayer_update(ch, steps[$ string(f)] ?? g.dt);
        at = "machine frame " + string(f);
        test_frame(ch, g.frames[f], worst, at);
        var log = __skelplayer_arr(g.frames[f], "log");
        test_ok(array_equals(ch.heard, log), at + ": " + string(ch.heard) + ", expected " + string(log));
        ch.heard = [];
        var states = __skelplayer_arr(g.frames[f], "states");
        for (i = 0; i < array_length(states); i++) {
            var tr = skelplayer_machine_get_transition(ch, i), now = skelplayer_machine_get_state(ch, i), want = string_split(states[i], " ");
            test_ok(now == want[0] && (tr == undefined) == (array_length(want) == 1) && (tr == undefined || (want[1] == tr.from + ">" + tr.to && abs(real(want[2]) - tr.progress) < 0.0001)), at + ": layer " + string(i) + " is " + now + " " + string(tr) + ", expected " + states[i]);
        }
        if (global.test.fail > 60) break;
    }
    test_log("     machine, largest difference: bones " + test_small(worst[0]) + ", corners " + test_small(worst[1]) + ", colours " + test_small(worst[2]));
    test_ok(worst[0] * 1000 < limit * 1000, "machine bones: " + worst[3]);
    test_ok(worst[1] * 1000 < limit * 1000, "machine corners differ");
    test_ok(worst[2] * 1000 < limit * 1000, "machine colours differ");
}
