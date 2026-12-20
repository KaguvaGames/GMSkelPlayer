// GMSkelPlayer: reading skeleton files (JSON 3.8, 4.2, 4.3), atlases and pictures.
// Names that start with __skelplayer are private.
//
// The data is turned into flat arrays once, so playing does not touch structs or names.

#macro SKELPLAYER_VERSION "1.0.0"

// Kinds of attachment
#macro __SKP_REGION 0
#macro __SKP_MESH 1
#macro __SKP_BOX 3
#macro __SKP_PATH 4
#macro __SKP_POINT 5
#macro __SKP_CLIP 6

// Points of a curve table. A curve that a table can't follow within 0.001 is solved exactly instead.
#macro __SKP_STEPS 64

// GameMaker's comparisons take numbers closer than 0.00001 as equal. Times are compared as (a - b) * __SKP_EXACT with 0 instead:
// otherwise events and changes that fall together with a frame come a frame earlier than in the official runtime.
#macro __SKP_EXACT 1000000000000
#macro __SKP_RAD 0.017453292519943295
#macro __SKP_DEG 57.295779513082323

/// Settings and the last error, shared by the whole library.
function __skelplayer_global() {
    static g = { error: "", warnings: [], exact: false, curves: {} };
    return g;
}

/// The reason the last load failed ("" when it worked).
function skelplayer_get_error() {
    return __skelplayer_global().error;
}

// ---- small helpers ------------------------------------------------------------------------------

/// A field of a parsed JSON object, or `def` when it is missing or null.
function __skelplayer_get(s, key, def) {
    if (!is_struct(s)) return def;
    var v = s[$ key];
    if (v == undefined || is_ptr(v)) return def;
    return v;
}

function __skelplayer_num(s, key, def) {
    var v = __skelplayer_get(s, key, def);
    return (is_numeric(v) && !is_nan(v) && !is_infinity(v)) ? real(v) : def;
}

function __skelplayer_bool(s, key, def) {
    var v = __skelplayer_get(s, key, def);
    return is_numeric(v) || is_bool(v) ? bool(v) : def;
}

function __skelplayer_arr(s, key) {
    var v = __skelplayer_get(s, key, undefined);
    return is_array(v) ? v : [];
}

/// Names of a parsed JSON object, sorted: GameMaker does not keep the order of the file.
function __skelplayer_names(s) {
    if (!is_struct(s)) return [];
    var n = struct_get_names(s);
    array_sort(n, true);
    return n;
}

/// Name -> number tables. The prefix keeps names such as "x" or "speed" apart from built-in names.
function __skelplayer_find(table, name) {
    var v = table[$ "k:" + string(name)];
    return v == undefined ? -1 : v;
}

function __skelplayer_fail(text) {
    throw { skelplayer: true, message: text };
}

function __skelplayer_warn(text) {
    array_push(__skelplayer_global().warnings, text);
}

function __skelplayer_hexdigit(c) {
    if (c >= 48 && c <= 57) return c - 48;
    if (c >= 97 && c <= 102) return c - 87;
    if (c >= 65 && c <= 70) return c - 55;
    return -1;
}

/// "rrggbbaa" or "rrggbb" -> [r, g, b, a] in 0..1, or a copy of `def`.
function __skelplayer_colour(hex, def) {
    var out = [], n = is_string(hex) ? string_length(hex) : 0;
    if (n == 6 || n == 8) {
        for (var i = 1; i < n; i += 2) {
            var h = __skelplayer_hexdigit(string_ord_at(hex, i)), l = __skelplayer_hexdigit(string_ord_at(hex, i + 1));
            if (h < 0 || l < 0) { out = []; break; }
            array_push(out, (h * 16 + l) / 255);
        }
    }
    if (array_length(out) == 0) {
        array_copy(out, 0, def, 0, array_length(def));
        return out;
    }
    if (array_length(out) == 3 && array_length(def) == 4) array_push(out, 1);
    if (array_length(out) > array_length(def)) array_resize(out, array_length(def));
    return out;
}

/// The time within a loop of `d` seconds. Added and wrapped twice, like the official runtime does: at the very end of a round that decides which key shows.
function __skelplayer_loop_time(time, d) {
    return (time mod d + d) mod d;
}

/// Arc cosine in degrees. A browser's own rounds numbers close to 1, which shows in almost straight limbs.
function __skelplayer_arccos(v) {
    return arctan2(sqrt((1 - v) * (1 + v)), v) * __SKP_DEG;
}

// ---- curves -------------------------------------------------------------------------------------

/// Height at `x` of the curve (0,0) (x1,y1) (x2,y2) (1,1).
function __skelplayer_bezier(x1, y1, x2, y2, xx) {
    x1 = clamp(x1, 0, 1);
    x2 = clamp(x2, 0, 1);
    var t = xx, u, err, d;
    repeat (8) {
        u = 1 - t;
        err = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t - xx;
        // Scaled: GameMaker's comparisons treat numbers closer than 0.00001 as equal.
        if (abs(err) * 100000 < 1) return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t;
        d = 3 * u * u * x1 + 6 * u * t * (x2 - x1) + 3 * t * t * (1 - x2);
        if (abs(d) * 1000000 < 1) break;
        t = clamp(t - err / d, 0, 1);
    }
    var lo = 0, hi = 1;
    t = xx;
    repeat (30) {
        u = 1 - t;
        err = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t - xx;
        if (abs(err) * 100000 < 1) break;
        if (err < 0) lo = t; else hi = t;
        t = (lo + hi) * 0.5;
    }
    u = 1 - t;
    return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t;
}

/// The stored form of a curve: 0 = straight, 1 = stepped, an array of 4 = solved exactly, or a table of heights.
function __skelplayer_curve(x1, y1, x2, y2) {
    x1 = round(x1 * 100000) / 100000;
    y1 = round(y1 * 100000) / 100000;
    x2 = round(x2 * 100000) / 100000;
    y2 = round(y2 * 100000) / 100000;
    if (__skelplayer_global().exact) return [x1, y1, x2, y2];
    var cache = __skelplayer_global().curves;
    var key = "k" + string_format(x1, 1, 5) + string_format(y1, 1, 5) + string_format(x2, 1, 5) + string_format(y2, 1, 5);
    var hit = cache[$ key];
    if (hit != undefined) return hit;
    var t = array_create(__SKP_STEPS + 2, 1);
    for (var i = 0; i <= __SKP_STEPS; i++) t[i] = __skelplayer_bezier(x1, y1, x2, y2, i / __SKP_STEPS);
    t[0] = 0;
    t[__SKP_STEPS] = 1;
    var good = true;
    for (var i = 0; i < __SKP_STEPS && good; i++) {
        good = abs(__skelplayer_bezier(x1, y1, x2, y2, (i + 0.5) / __SKP_STEPS) - (t[i] + t[i + 1]) * 0.5) < 0.001;
    }
    if (!good) t = [x1, y1, x2, y2];
    cache[$ key] = t;
    return t;
}

/// Reads the curves of key `i` into `out`, one for each of its `n` values.
function __skelplayer_read_curve(keys, i, vals, n, v4, out) {
    var key = keys[i], c = __skelplayer_get(key, "curve", undefined), j;
    var last = i + 1 >= array_length(keys);
    if (c == "stepped") {
        for (j = 0; j < n; j++) array_push(out, 1);
        return;
    }
    if (c == undefined || is_string(c) || last) {
        for (j = 0; j < n; j++) array_push(out, 0);
        return;
    }
    if (is_numeric(c) || (!v4 && is_array(c) && array_length(c) == 4)) {
        // 3.8: one curve in 0..1 units for every value of the key.
        var one = is_array(c) ? __skelplayer_curve(c[0], c[1], c[2], c[3])
            : __skelplayer_curve(c, __skelplayer_num(key, "c2", 0), __skelplayer_num(key, "c3", 1), __skelplayer_num(key, "c4", 1));
        for (j = 0; j < n; j++) array_push(out, one);
        return;
    }
    var t1 = __skelplayer_num(key, "time", 0), dt = __skelplayer_num(keys[i + 1], "time", 0) - t1;
    if (dt == 0) dt = 1;
    // A value that does not change has no shape of its own: it takes the first one that has.
    var made = array_create(n, undefined), first = undefined, m = array_length(c), p = 0;
    for (j = 0; j < n && p + 3 < m; j++) {
        var v1 = vals[i * n + j], dv = vals[(i + 1) * n + j] - v1;
        if (abs(dv) * 1000000000 > 1) {
            made[j] = __skelplayer_curve((c[p] - t1) / dt, (c[p + 1] - v1) / dv, (c[p + 2] - t1) / dt, (c[p + 3] - v1) / dv);
            first ??= made[j];
        }
        p += 4;
    }
    if (first == undefined) first = 0;
    for (j = 0; j < n; j++) array_push(out, made[j] ?? first);
}

/// A timeline: [kind, target, times, values, curves, number of keys, values per key, extra...]
function __skelplayer_timeline(kind, target, keys, n, read, v4) {
    var count = array_length(keys), times = [], vals = [], curves = [], i, prev = -1;
    for (i = 0; i < count; i++) {
        var t = __skelplayer_num(keys[i], "time", 0);
        if (t < prev) __skelplayer_fail("the keys of a timeline are not in order of time");
        prev = t;
        array_push(times, t);
        read(keys[i], vals);
    }
    for (i = 0; i < count; i++) __skelplayer_read_curve(keys, i, vals, n, v4, curves);
    return [kind, target, times, vals, curves, count, n];
}

// ---- skeleton -----------------------------------------------------------------------------------

/// Everything that characters of one kind share. Made by the skelplayer_load functions.
function SkelPlayerSkeleton() constructor {
    name = "";
    version = "";
    bounds = { x: 0, y: 0, width: 0, height: 0 };
    warnings = [];
    freed = false;

    bone_count = 0; bone_names = []; bone_index = {}; bone_parent = []; bone_length = []; bone_setup = []; bone_inherit = []; bone_below = []; bone_all = []; bone_children = [];
    slot_count = 0; slot_names = []; slot_index = {}; slot_bone = []; slot_att = []; slot_colour = []; slot_dark = []; slot_has_dark = []; slot_blend = [];
    att_names = []; att_index = [];
    skins = []; skin_names = []; skin_index = {};
    ik = []; ik_setup = []; con = []; con_setup = []; steps = []; physics_count = 0;
    event_names = []; event_defs = {};
    anims = []; anim_names = []; anim_index = {};
    deform_count = 0; deform_index = {}; deform_slot = [];
    order = [];
    atts = [];
    machines = undefined;
    machine_cache = {};
    own = [];

    pages = [];
    images = {};
    textures_done = false;
}

function __skelplayer_bone(sk, n) {
    var i = __skelplayer_find(sk.bone_index, n);
    if (i < 0) __skelplayer_fail("unknown bone '" + string(n) + "'");
    return i;
}

function __skelplayer_slot(sk, n) {
    var i = __skelplayer_find(sk.slot_index, n);
    if (i < 0) __skelplayer_fail("unknown slot '" + string(n) + "'");
    return i;
}

/// The number of an attachment name within its slot. New names are added.
function __skelplayer_att_id(sk, slot, name) {
    var aid = __skelplayer_find(sk.att_index[slot], name);
    if (aid < 0) {
        aid = array_length(sk.att_names[slot]);
        array_push(sk.att_names[slot], string(name));
        sk.att_index[slot][$ "k:" + string(name)] = aid;
    }
    return aid;
}

/// The number under which deform keys of an attachment are kept.
function __skelplayer_deform_id(sk, slot, name) {
    var k = "k:" + string(slot) + "/" + string(name), v = sk.deform_index[$ k];
    if (v == undefined) {
        v = sk.deform_count++;
        sk.deform_index[$ k] = v;
        array_push(sk.deform_slot, slot);
    }
    return v;
}

function __skelplayer_inherit(name) {
    switch (name) {
        case "onlyTranslation": return 1;
        case "noRotationOrReflection": return 2;
        case "noScale": return 3;
        case "noScaleOrReflection": return 4;
    }
    return 0;
}

/// Which format a file is in: { v4, text }. Fails for a version this player does not know.
function __skelplayer_check_version(root) {
    var head = __skelplayer_get(root, "skeleton", undefined);
    if (!is_struct(head) || !is_array(__skelplayer_get(root, "bones", undefined))) __skelplayer_fail("not a skeleton JSON file");
    var text = string(__skelplayer_get(head, "spine", ""));
    if (text == "") __skelplayer_fail("the file does not say its format version");
    var parts = string_split(text, "."), major = -1, minor = -1;
    if (string_digits(parts[0]) != "") major = real(string_digits(parts[0]));
    if (array_length(parts) > 1 && string_digits(parts[1]) != "") minor = real(string_digits(parts[1]));
    var ok = (major == 3 && minor == 8) || (major == 4 && minor >= 0 && minor <= 3);
    if (!ok) __skelplayer_fail("format version " + text + " is not supported (this player reads 3.8 and 4.0 to 4.3)");
    if (major == 4 && minor < 2) __skelplayer_warn("format " + text + " is read like 4.2, but Rigby2D does not write it, so it was not tested");
    return { v4: major == 4, text: text };
}

function __skelplayer_read(root, name) {
    var ver = __skelplayer_check_version(root), v4 = ver.v4;
    var sk = new SkelPlayerSkeleton(), i, j, k, o, n;
    sk.name = name;
    sk.version = ver.text;
    var head = root.skeleton;
    sk.bounds = { x: __skelplayer_num(head, "x", 0), y: __skelplayer_num(head, "y", 0), width: __skelplayer_num(head, "width", 0), height: __skelplayer_num(head, "height", 0) };

    // Bones
    var bones = root.bones;
    sk.bone_count = array_length(bones);
    if (sk.bone_count == 0) __skelplayer_fail("the skeleton has no bones");
    for (i = 0; i < sk.bone_count; i++) {
        o = bones[i];
        if (!is_struct(o)) __skelplayer_fail("bone " + string(i) + " is not an object");
        n = string(__skelplayer_get(o, "name", ""));
        var p = __skelplayer_get(o, "parent", undefined);
        if (p != undefined) {
            p = __skelplayer_find(sk.bone_index, p);
            if (p < 0) __skelplayer_fail("bone '" + n + "' comes before its parent, or the parent is missing");
        }
        array_push(sk.bone_names, n);
        sk.bone_index[$ "k:" + n] = i;
        array_push(sk.bone_parent, p ?? -1);
        array_push(sk.bone_length, __skelplayer_num(o, "length", 0));
        array_push(sk.bone_setup, __skelplayer_num(o, "x", 0), __skelplayer_num(o, "y", 0), __skelplayer_num(o, "rotation", 0),
            __skelplayer_num(o, "scaleX", 1), __skelplayer_num(o, "scaleY", 1), __skelplayer_num(o, "shearX", 0), __skelplayer_num(o, "shearY", 0));
        array_push(sk.bone_inherit, __skelplayer_inherit(__skelplayer_get(o, "inherit", __skelplayer_get(o, "transform", "normal"))));
        array_push(sk.bone_below, [i]);
        array_push(sk.bone_all, i);
        array_push(sk.bone_children, []);
    }
    // Each bone's own number and those below it, in order.
    for (i = 1; i < sk.bone_count; i++) {
        j = sk.bone_parent[i];
        while (j >= 0) {
            array_push(sk.bone_below[j], i);
            array_push(sk.bone_children[j], i);
            j = sk.bone_parent[j];
        }
    }

    // Slots
    var slots = __skelplayer_arr(root, "slots");
    sk.slot_count = array_length(slots);
    for (i = 0; i < sk.slot_count; i++) {
        o = slots[i];
        n = string(__skelplayer_get(o, "name", ""));
        array_push(sk.slot_names, n);
        sk.slot_index[$ "k:" + n] = i;
        array_push(sk.slot_bone, __skelplayer_bone(sk, __skelplayer_get(o, "bone", "")));
        array_push(sk.att_names, []);
        array_push(sk.att_index, {});
        var a = __skelplayer_get(o, "attachment", undefined);
        array_push(sk.slot_att, a == undefined ? -1 : __skelplayer_att_id(sk, i, a));
        var c = __skelplayer_colour(__skelplayer_get(o, "color", undefined), [1, 1, 1, 1]);
        array_push(sk.slot_colour, c[0], c[1], c[2], c[3]);
        var dk = __skelplayer_get(o, "dark", undefined);
        c = __skelplayer_colour(dk, [0, 0, 0]);
        array_push(sk.slot_dark, c[0], c[1], c[2]);
        array_push(sk.slot_has_dark, dk != undefined);
        var b = __skelplayer_get(o, "blend", "normal");
        array_push(sk.slot_blend, b == "additive" ? 1 : (b == "multiply" ? 2 : (b == "screen" ? 3 : 0)));
        array_push(sk.order, i);
    }

    // Skins. Skin 0 is always "default".
    var raw = __skelplayer_get(root, "skins", []), list = [];
    if (is_array(raw)) list = raw;
    else {
        var keys = __skelplayer_names(raw);
        for (i = 0; i < array_length(keys); i++) array_push(list, { name: keys[i], attachments: raw[$ keys[i]] });
    }
    array_push(sk.skins, { name: "default", atts: array_create(sk.slot_count, undefined), constraints: [], every: [] });
    for (i = 0; i < array_length(list); i++) {
        n = string(__skelplayer_get(list[i], "name", ""));
        var skin = sk.skins[0];
        if (n != "default") {
            skin = { name: n, atts: array_create(sk.slot_count, undefined), constraints: [], every: [] };
            array_push(sk.skins, skin);
        }
        var lists = ["constraints", "ik", "transform", "path", "physics"];
        for (j = 0; j < 5; j++) {
            var more = __skelplayer_arr(list[i], lists[j]);
            for (k = 0; k < array_length(more); k++) array_push(skin.constraints, string(more[k]));
        }
        var by_slot = __skelplayer_get(list[i], "attachments", undefined), snames = __skelplayer_names(by_slot);
        for (j = 0; j < array_length(snames); j++) {
            var s = __skelplayer_slot(sk, snames[j]), by_att = by_slot[$ snames[j]], anames = __skelplayer_names(by_att);
            skin.atts[s] ??= [];
            for (k = 0; k < array_length(anames); k++) {
                var att = __skelplayer_read_attachment(sk, s, anames[k], by_att[$ anames[k]]);
                skin.atts[s][__skelplayer_att_id(sk, s, anames[k])] = att;
                array_push(sk.atts, att);
                array_push(skin.every, att);
            }
        }
    }
    for (i = 0; i < array_length(sk.skins); i++) {
        array_push(sk.skin_names, sk.skins[i].name);
        sk.skin_index[$ "k:" + sk.skins[i].name] = i;
    }
    for (i = 0; i < array_length(sk.atts); i++) __skelplayer_link(sk, sk.atts[i]);

    // Events
    var ev = __skelplayer_get(root, "events", undefined);
    sk.event_names = __skelplayer_names(ev);
    for (i = 0; i < array_length(sk.event_names); i++) sk.event_defs[$ "k:" + sk.event_names[i]] = ev[$ sk.event_names[i]];

    // Animations: the names first, the slider constraints use them.
    var an = __skelplayer_get(root, "animations", undefined);
    sk.anim_names = __skelplayer_names(an);
    for (i = 0; i < array_length(sk.anim_names); i++) sk.anim_index[$ "k:" + sk.anim_names[i]] = i;
    __skelplayer_read_constraints(sk, root);
    for (i = 0; i < array_length(sk.anim_names); i++) array_push(sk.anims, __skelplayer_read_animation(sk, sk.anim_names[i], an[$ sk.anim_names[i]], v4));

    // Names that only the keys use leave holes in the skins: fill them.
    for (i = 0; i < array_length(sk.skins); i++) {
        for (j = 0; j < sk.slot_count; j++) {
            var row = sk.skins[i].atts[j], want = array_length(sk.att_names[j]);
            if (row == undefined) continue;
            var full = array_create(want, undefined);
            for (k = 0; k < array_length(row); k++) if (is_struct(row[k])) full[k] = row[k];
            sk.skins[i].atts[j] = full;
        }
    }
    sk.machines = __skelplayer_machines_read(sk, __skelplayer_get(root, "stateMachines", undefined));
    return sk;
}

// ---- attachments --------------------------------------------------------------------------------

/// Puts the vertices of a mesh, box, path or mask in `att`: loose points, or [count, bone, x, y, weight, ...] for each.
function __skelplayer_read_vertices(sk, att, raw, count, what) {
    var n = array_length(raw), i;
    for (i = 0; i < n; i++) if (!is_numeric(raw[i])) __skelplayer_fail(what + " has a vertex that is not a number");
    att.count = count;
    att.weighted = n > count * 2;
    if (!att.weighted) {
        if (n < count * 2) __skelplayer_fail(what + " has " + string(n div 2) + " vertices, but needs " + string(count));
        att.verts = raw;
        att.floats = count * 2;
        return;
    }
    var p = 0, floats = 0;
    for (i = 0; i < count; i++) {
        if (p >= n) __skelplayer_fail(what + " ends in the middle of its vertices");
        var c = raw[p];
        if (c < 1 || c > sk.bone_count || frac(c) != 0 || p + c * 4 >= n + 0.5) __skelplayer_fail(what + " has damaged weights");
        for (var j = 0; j < c; j++) {
            var b = raw[p + 1 + j * 4];
            if (b < 0 || b >= sk.bone_count || frac(b) != 0) __skelplayer_fail(what + " uses bone " + string(b) + ", which does not exist");
        }
        p += 1 + c * 4;
        floats += c * 2;
    }
    att.verts = raw;
    att.floats = floats;
}

function __skelplayer_read_attachment(sk, slot, key, a) {
    var kind = string(__skelplayer_get(a, "type", "region")), what = "attachment '" + key + "'", i;
    var att = { name: key, kind: __SKP_REGION, slot: slot, image: string(__skelplayer_get(a, "path", __skelplayer_get(a, "name", key))), colour: undefined, tinted: false, parts: undefined,
        verts: [], weighted: false, count: 0, floats: 0, uvs: [], tris: [], frames: [], deform: -1, sequence: undefined,
        width: __skelplayer_num(a, "width", 0), height: __skelplayer_num(a, "height", 0), link: undefined, full: undefined, label: what };
    att.colour = __skelplayer_colour(__skelplayer_get(a, "color", undefined), [1, 1, 1, 1]);
    att.tinted = att.colour[0] != 1 || att.colour[1] != 1 || att.colour[2] != 1 || att.colour[3] != 1;
    att.deform = __skelplayer_deform_id(sk, slot, key);
    var sq = __skelplayer_get(a, "sequence", undefined);
    if (is_struct(sq)) {
        att.sequence = { count: clamp(round(__skelplayer_num(sq, "count", 1)), 1, 10000), start: __skelplayer_num(sq, "start", 1), digits: clamp(__skelplayer_num(sq, "digits", 0), 0, 12), setup: __skelplayer_num(sq, "setup", 0) };
    }
    switch (kind) {
        case "region":
        case "point":
            var rx = __skelplayer_num(a, "rotation", 0), sx = __skelplayer_num(a, "scaleX", 1), sy = __skelplayer_num(a, "scaleY", 1);
            att.kind = kind == "region" ? __SKP_REGION : __SKP_POINT;
            att.offset = [cos(rx * __SKP_RAD) * sx, sin(rx * __SKP_RAD) * sx, -sin(rx * __SKP_RAD) * sy, cos(rx * __SKP_RAD) * sy, __skelplayer_num(a, "x", 0), __skelplayer_num(a, "y", 0)];
            att.rotation = rx;
            if (kind == "point") break;
            att.count = 4;
            att.floats = 8;
            att.uvs = [0, 0, 1, 0, 1, 1, 0, 1];
            att.tris = [0, 1, 2, 0, 2, 3];
            att.verts = __skelplayer_region_corners(att, 0, 0, 1, 1);
            break;
        case "mesh":
            att.kind = __SKP_MESH;
            att.uvs = __skelplayer_arr(a, "uvs");
            att.tris = __skelplayer_arr(a, "triangles");
            var n = array_length(att.uvs) div 2;
            for (i = 0; i < array_length(att.uvs); i++) if (!is_numeric(att.uvs[i])) __skelplayer_fail(what + " has a texture position that is not a number");
            for (i = 0; i < array_length(att.tris); i++) {
                var t = att.tris[i];
                if (!is_numeric(t) || t < 0 || t >= n) __skelplayer_fail(what + " has a triangle with vertex " + string(t) + ", which does not exist");
            }
            if (array_length(att.tris) mod 3 != 0) __skelplayer_fail(what + " has a triangle with missing corners");
            __skelplayer_read_vertices(sk, att, __skelplayer_arr(a, "vertices"), n, what);
            break;
        case "linkedmesh":
            att.kind = __SKP_MESH;
            att.link = { parent: __skelplayer_get(a, "parent", __skelplayer_get(a, "source", "")), skin: __skelplayer_get(a, "skin", "default"),
                deform: __skelplayer_bool(a, "deform", __skelplayer_bool(a, "timelines", true)) };
            break;
        case "boundingbox":
        case "path":
        case "clipping":
            att.kind = kind == "boundingbox" ? __SKP_BOX : (kind == "path" ? __SKP_PATH : __SKP_CLIP);
            __skelplayer_read_vertices(sk, att, __skelplayer_arr(a, "vertices"), clamp(round(__skelplayer_num(a, "vertexCount", 0)), 0, 100000), what);
            if (kind == "path") {
                att.closed = __skelplayer_bool(a, "closed", false);
                att.constant_speed = __skelplayer_bool(a, "constantSpeed", true);
                att.lengths = __skelplayer_arr(a, "lengths");
            }
            if (kind == "clipping") {
                var e = __skelplayer_get(a, "end", undefined);
                att.end_slot = e == undefined ? -1 : __skelplayer_slot(sk, e);
                if (att.end_slot == slot) att.end_slot = -1;   // ending at its own slot means: to the end
                att.inverse = __skelplayer_bool(a, "inverse", false);
            }
            break;
        default:
            att.kind = __SKP_POINT;
            att.offset = [1, 0, 0, 1, 0, 0];
            att.rotation = 0;
            __skelplayer_warn(what + " has the unknown type '" + kind + "' and is not shown");
    }
    return att;
}

/// Corners of a region in its bone's space, for the part of the picture from (u0, v0) to (u1, v1).
function __skelplayer_region_corners(att, u0, v0, u1, v1) {
    var o = att.offset, w = att.width, h = att.height, out = [];
    var us = [u0, u1, u1, u0], vs = [v0, v0, v1, v1];
    for (var i = 0; i < 4; i++) {
        var lx = (us[i] - 0.5) * w, ly = (0.5 - vs[i]) * h;
        array_push(out, o[0] * lx + o[2] * ly + o[4], o[1] * lx + o[3] * ly + o[5]);
    }
    return out;
}

/// A linked mesh takes the shape of another mesh, in its own picture.
function __skelplayer_link(sk, att) {
    if (att.link == undefined) return;
    var l = att.link, aid = __skelplayer_find(sk.att_index[att.slot], l.parent), from = undefined;
    if (aid >= 0) {
        var si = __skelplayer_find(sk.skin_index, l.skin), tries = [si, 0], i;
        for (i = 0; i < array_length(sk.skins); i++) array_push(tries, i);
        for (i = 0; i < array_length(tries) && from == undefined; i++) {
            if (tries[i] < 0) continue;
            var row = sk.skins[tries[i]].atts[att.slot];
            if (row != undefined && aid < array_length(row) && is_struct(row[aid]) && row[aid].kind == __SKP_MESH && row[aid].link == undefined) from = row[aid];
        }
    }
    if (from == undefined) {
        att.kind = __SKP_POINT;
        att.offset = [1, 0, 0, 1, 0, 0];
        att.rotation = 0;
        __skelplayer_warn(att.label + " is linked to the mesh '" + string(l.parent) + "', which is missing, so it is not shown");
        return;
    }
    att.uvs = from.uvs;
    att.tris = from.tris;
    att.verts = from.verts;
    att.count = from.count;
    att.floats = from.floats;
    att.weighted = from.weighted;
    if (l.deform) att.deform = from.deform;
}

// ---- constraints --------------------------------------------------------------------------------

#macro __SKP_CON_TRANSFORM 1
#macro __SKP_CON_PATH 2
#macro __SKP_CON_PHYSICS 3
#macro __SKP_CON_SLIDER 4

function __skelplayer_prop(name) {
    switch (name) {
        case "rotate": return 0;
        case "x": return 1;
        case "y": return 2;
        case "scaleX": return 3;
        case "scaleY": return 4;
        case "shearY": return 5;
    }
    return -1;
}

function __skelplayer_read_constraints(sk, root) {
    var raw = [], i, j, types = ["ik", "transform", "path", "physics"];
    // 4.3 keeps one list in the order of use; older files keep a list for each type, with an order.
    var every = __skelplayer_get(root, "constraints", undefined);
    if (is_array(every)) {
        for (i = 0; i < array_length(every); i++) array_push(raw, { type: string(__skelplayer_get(every[i], "type", "")), order: i, data: every[i] });
    }
    else {
        for (i = 0; i < 4; i++) {
            var l = __skelplayer_arr(root, types[i]);
            for (j = 0; j < array_length(l); j++) array_push(raw, { type: types[i], order: __skelplayer_num(l[j], "order", j), data: l[j] });
        }
    }
    for (i = 0; i < array_length(raw); i++) {
        var r = raw[i], d = r.data, c = undefined;
        if (r.type == "ik") {
            c = { name: string(d.name), target: __skelplayer_bone(sk, __skelplayer_get(d, "target", "")), bones: __skelplayer_bone_list(sk, d), uniform: __skelplayer_bool(d, "uniform", false),
                skin: __skelplayer_bool(d, "skin", false), index: array_length(sk.ik) };
            array_push(sk.ik, c);
            array_push(sk.ik_setup, __skelplayer_num(d, "mix", 1), __skelplayer_num(d, "softness", 0), __skelplayer_bool(d, "bendPositive", true),
                __skelplayer_bool(d, "compress", false), __skelplayer_bool(d, "stretch", false));
            array_push(sk.steps, { order: r.order, at: i, ik: true, index: c.index });
            continue;
        }
        switch (r.type) {
            case "transform": c = __skelplayer_read_transform(sk, d); break;
            case "path": c = __skelplayer_read_path(sk, d); break;
            case "physics": c = __skelplayer_read_physics(sk, d); break;
            case "slider": c = __skelplayer_read_slider(sk, d); break;
            default: __skelplayer_warn("the constraint type '" + r.type + "' is unknown and is left out");
        }
        if (c == undefined) continue;
        c.name = string(__skelplayer_get(d, "name", ""));
        c.skin = __skelplayer_bool(d, "skin", false);
        array_push(sk.steps, { order: r.order, at: i, ik: false, index: array_length(sk.con) });
        array_push(sk.con, c);
        array_push(sk.con_setup, c.setup);
    }
    array_sort(sk.steps, function(a, b) { return a.order != b.order ? sign(a.order - b.order) : a.at - b.at; });
}

function __skelplayer_bone_list(sk, d) {
    var names = __skelplayer_arr(d, "bones"), out = [];
    for (var i = 0; i < array_length(names); i++) array_push(out, __skelplayer_bone(sk, names[i]));
    return out;
}

function __skelplayer_read_transform(sk, d) {
    var i, j, off = ["rotation", "x", "y", "scaleX", "scaleY", "shearY"], props = ["rotate", "x", "y", "scaleX", "scaleY", "shearY"];
    var c = { type: __SKP_CON_TRANSFORM, bones: __skelplayer_bone_list(sk, d), source: __skelplayer_bone(sk, __skelplayer_get(d, "source", __skelplayer_get(d, "target", ""))), offsets: [], props: [] };
    for (i = 0; i < 6; i++) array_push(c.offsets, __skelplayer_num(d, off[i], 0));
    c.setup = __skelplayer_transform_mix(d);
    var p = __skelplayer_get(d, "properties", undefined);
    if (is_struct(p)) {
        // 4.3: any property of the source can drive any property of the bones.
        for (i = 0; i < 6; i++) {
            var from = __skelplayer_get(p, props[i], undefined), to = __skelplayer_get(from, "to", undefined);
            if (from == undefined) continue;
            for (j = 0; j < 6; j++) {
                var t = __skelplayer_get(to, props[j], undefined);
                if (t != undefined) array_push(c.props, [i, __skelplayer_num(from, "offset", 0), j, __skelplayer_num(t, "offset", 0), __skelplayer_num(t, "max", 1), __skelplayer_num(t, "scale", 1)]);
            }
        }
    }
    else for (i = 0; i < 6; i++) array_push(c.props, [i, 0, i, 0, 1, 1]);
    var loc = __skelplayer_bool(d, "local", false);
    c.local_source = __skelplayer_bool(d, "localSource", loc);
    c.local_target = __skelplayer_bool(d, "localTarget", loc);
    c.additive = __skelplayer_bool(d, "additive", __skelplayer_bool(d, "relative", false));
    c.clamped = __skelplayer_bool(d, "clamp", false);
    return array_length(c.bones) ? c : undefined;
}

/// The six mixes of a transform constraint or of one of its keys, in the old and the new spelling.
function __skelplayer_transform_mix(d) {
    if (struct_exists(d, "rotateMix") || struct_exists(d, "translateMix") || struct_exists(d, "scaleMix") || struct_exists(d, "shearMix")) {
        var t = __skelplayer_num(d, "translateMix", 1), s = __skelplayer_num(d, "scaleMix", 1);
        return [__skelplayer_num(d, "rotateMix", 1), t, t, s, s, __skelplayer_num(d, "shearMix", 1)];
    }
    var mx = __skelplayer_num(d, "mixX", 1), ms = __skelplayer_num(d, "mixScaleX", 1);
    return [__skelplayer_num(d, "mixRotate", 1), mx, __skelplayer_num(d, "mixY", mx), ms, __skelplayer_num(d, "mixScaleY", ms), __skelplayer_num(d, "mixShearY", 1)];
}

/// Rotation, x and y mix of a path constraint or of one of its keys.
function __skelplayer_path_mix(d) {
    if (struct_exists(d, "rotateMix") || struct_exists(d, "translateMix")) {
        var t = __skelplayer_num(d, "translateMix", 1);
        return [__skelplayer_num(d, "rotateMix", 1), t, t];
    }
    var mx = __skelplayer_num(d, "mixX", 1);
    return [__skelplayer_num(d, "mixRotate", 1), mx, __skelplayer_num(d, "mixY", mx)];
}

function __skelplayer_read_path(sk, d) {
    var m = __skelplayer_path_mix(d), space = __skelplayer_get(d, "spacingMode", "length"), turn = __skelplayer_get(d, "rotateMode", "tangent");
    var c = { type: __SKP_CON_PATH, bones: __skelplayer_bone_list(sk, d), slot: __skelplayer_slot(sk, __skelplayer_get(d, "slot", __skelplayer_get(d, "target", ""))),
        percent: __skelplayer_get(d, "positionMode", "percent") == "percent",
        spacing: space == "percent" ? 1 : (space == "fixed" ? 2 : (space == "proportional" ? 3 : 0)),
        rotate: turn == "chain" ? 1 : (turn == "chainScale" ? 2 : 0), offset: __skelplayer_num(d, "rotation", 0),
        setup: [__skelplayer_num(d, "position", 0), __skelplayer_num(d, "spacing", 0), m[0], m[1], m[2]] };
    return array_length(c.bones) ? c : undefined;
}

function __skelplayer_read_physics(sk, d) {
    var keys = ["inertia", "strength", "damping", "mass", "wind", "gravity", "mix"], def = [0.5, 100, 0.85, 1, 0, 0, 1];
    var b = __skelplayer_bone(sk, __skelplayer_get(d, "bone", "")), sy = __skelplayer_get(d, "scaleY", "none");
    var c = { type: __SKP_CON_PHYSICS, bones: [b], bone: b, px: __skelplayer_num(d, "x", 0), py: __skelplayer_num(d, "y", 0), turn: __skelplayer_num(d, "rotate", 0), scale: __skelplayer_num(d, "scaleX", 0),
        shear: __skelplayer_num(d, "shearX", 0), volume: sy == "uniform" ? 1 : (sy == "volume" ? 2 : 0), limit: __skelplayer_num(d, "limit", 5000), fps: clamp(__skelplayer_num(d, "fps", 60), 1, 1000),
        shared: [], setup: [], sim: sk.physics_count++ };
    for (var i = 0; i < 7; i++) {
        array_push(c.setup, __skelplayer_num(d, keys[i], def[i]));
        array_push(c.shared, __skelplayer_bool(d, keys[i] + "Global", false));
    }
    return c;
}

function __skelplayer_read_slider(sk, d) {
    var a = __skelplayer_find(sk.anim_index, __skelplayer_get(d, "animation", "")), b = __skelplayer_get(d, "bone", undefined);
    if (a < 0) {
        __skelplayer_warn("a slider constraint uses a missing animation and is left out");
        return undefined;
    }
    return { type: __SKP_CON_SLIDER, bones: [], animation: a, bone: b == undefined ? -1 : __skelplayer_bone(sk, b), prop: max(0, __skelplayer_prop(__skelplayer_get(d, "property", "rotate"))),
        scale: __skelplayer_num(d, "scale", 1), offset: __skelplayer_num(d, "offset", 0), local: __skelplayer_bool(d, "local", false), loop: __skelplayer_bool(d, "loop", false),
        additive: __skelplayer_bool(d, "additive", false), setup: [__skelplayer_num(d, "time", 0), __skelplayer_num(d, "mix", 1)] };
}

// ---- animations ---------------------------------------------------------------------------------

// Kinds of timeline. The first four write numbers: their target is the place of the first number in the character's array.
#macro __SKP_T_ADD 0
#macro __SKP_T_MUL 1
#macro __SKP_T_COLOUR 2
#macro __SKP_T_DARK 3
#macro __SKP_T_INHERIT 10
#macro __SKP_T_ATTACH 20
#macro __SKP_T_DEFORM 30
#macro __SKP_T_SEQUENCE 31
#macro __SKP_T_ORDER 32
#macro __SKP_T_IK 40
#macro __SKP_T_CON 41

/// Some of the values of a timeline as a timeline of their own.
function __skelplayer_columns(tl, kind, target, first, n) {
    var vals = [], curves = [], count = tl[5], every = tl[6];
    for (var i = 0; i < count; i++) for (var j = first; j < first + n; j++) {
        array_push(vals, tl[3][i * every + j]);
        array_push(curves, tl[4][i * every + j]);
    }
    return [kind, target, tl[2], vals, curves, count, n];
}

/// The keys of one kind for a bone, or undefined when there are none.
function __skelplayer_keys(by, kind) {
    var k = __skelplayer_get(by, kind, undefined);
    return is_array(k) && array_length(k) ? k : undefined;
}

function __skelplayer_read_animation(sk, name, a, v4) {
    static read_value = function(k, out) { array_push(out, __skelplayer_num(k, "value", __skelplayer_num(k, "angle", 0))); };
    static read_value1 = function(k, out) { array_push(out, __skelplayer_num(k, "value", 1)); };
    static read_xy = function(k, out) { array_push(out, __skelplayer_num(k, "x", 0), __skelplayer_num(k, "y", 0)); };
    static read_xy1 = function(k, out) { array_push(out, __skelplayer_num(k, "x", 1), __skelplayer_num(k, "y", 1)); };
    static read_rgba = function(k, out) { var c = __skelplayer_colour(__skelplayer_get(k, "color", undefined), [1, 1, 1, 1]); array_push(out, c[0], c[1], c[2], c[3]); };
    static read_rgb = function(k, out) { var c = __skelplayer_colour(__skelplayer_get(k, "color", undefined), [1, 1, 1]); array_push(out, c[0], c[1], c[2]); };
    static read_rgba2 = function(k, out) {
        var c = __skelplayer_colour(__skelplayer_get(k, "light", undefined), [1, 1, 1, 1]), d = __skelplayer_colour(__skelplayer_get(k, "dark", undefined), [0, 0, 0]);
        array_push(out, c[0], c[1], c[2], c[3], d[0], d[1], d[2]);
    };
    static read_rgb2 = function(k, out) {
        var c = __skelplayer_colour(__skelplayer_get(k, "light", undefined), [1, 1, 1]), d = __skelplayer_colour(__skelplayer_get(k, "dark", undefined), [0, 0, 0]);
        array_push(out, c[0], c[1], c[2], d[0], d[1], d[2]);
    };
    static read_none = function(k, out) {};
    static read_mix = function(k, out) { array_push(out, __skelplayer_num(k, "mix", 1), __skelplayer_num(k, "softness", 0)); };

    var anim = { name: name, duration: 0, lines: [], event_times: [], events: [], markers: [] };
    static pairs = ["translate", "scale", "shear"];
    static known = ["rotate", "translate", "translatex", "translatey", "scale", "scalex", "scaley", "shear", "shearx", "sheary", "inherit", "transform"];
    var lines = anim.lines, i, j, k, m, names, kinds, keys, tl, part;

    // Bones
    part = __skelplayer_get(a, "bones", undefined);
    names = __skelplayer_names(part);
    for (i = 0; i < array_length(names); i++) {
        var b = __skelplayer_bone(sk, names[i]), by = part[$ names[i]];
        var at7 = b * 7;
        keys = __skelplayer_keys(by, "rotate");
        if (keys != undefined) array_push(lines, __skelplayer_timeline(__SKP_T_ADD, at7 + 2, keys, 1, read_value, v4));
        // Two-axis timelines and those of one axis. Where a bone has both, the one-axis timeline wins.
        for (j = 0; j < 3; j++) {
            var what = pairs[j], place = at7 + (j == 0 ? 0 : (j == 1 ? 3 : 5)), kind = j == 1 ? __SKP_T_MUL : __SKP_T_ADD;
            var kx = __skelplayer_keys(by, what + "x"), ky = __skelplayer_keys(by, what + "y");
            keys = __skelplayer_keys(by, what);
            if (keys != undefined && (kx == undefined || ky == undefined)) {
                tl = __skelplayer_timeline(kind, place, keys, 2, j == 1 ? read_xy1 : read_xy, v4);
                if (kx != undefined) tl = __skelplayer_columns(tl, kind, place + 1, 1, 1);
                else if (ky != undefined) tl = __skelplayer_columns(tl, kind, place, 0, 1);
                array_push(lines, tl);
            }
            if (kx != undefined) array_push(lines, __skelplayer_timeline(kind, place, kx, 1, j == 1 ? read_value1 : read_value, v4));
            if (ky != undefined) array_push(lines, __skelplayer_timeline(kind, place + 1, ky, 1, j == 1 ? read_value1 : read_value, v4));
        }
        keys = __skelplayer_keys(by, "inherit") ?? __skelplayer_keys(by, "transform");
        if (keys != undefined) {
            tl = __skelplayer_timeline(__SKP_T_INHERIT, b, keys, 0, read_none, v4);
            for (k = 0; k < array_length(keys); k++) array_push(tl[3], __skelplayer_inherit(__skelplayer_get(keys[k], "inherit", __skelplayer_get(keys[k], "value", "normal"))));
            array_push(lines, tl);
        }
        kinds = __skelplayer_names(by);
        for (j = 0; j < array_length(kinds); j++) if (!array_contains(known, kinds[j])) {
            __skelplayer_warn("animation '" + name + "': the bone timeline '" + kinds[j] + "' is unknown and is left out");
        }
    }

    // Slots
    part = __skelplayer_get(a, "slots", undefined);
    names = __skelplayer_names(part);
    for (i = 0; i < array_length(names); i++) {
        var s = __skelplayer_slot(sk, names[i]), bys = part[$ names[i]];
        kinds = __skelplayer_names(bys);
        for (j = 0; j < array_length(kinds); j++) {
            keys = bys[$ kinds[j]];
            if (!is_array(keys) || array_length(keys) == 0) continue;
            switch (kinds[j]) {
                case "attachment":
                    tl = __skelplayer_timeline(__SKP_T_ATTACH, s, keys, 0, read_none, v4);
                    for (k = 0; k < array_length(keys); k++) {
                        var an = __skelplayer_get(keys[k], "name", undefined);
                        array_push(tl[3], an == undefined ? -1 : __skelplayer_att_id(sk, s, an));
                    }
                    break;
                case "color":
                case "rgba": tl = __skelplayer_timeline(__SKP_T_COLOUR, s * 4, keys, 4, read_rgba, v4); break;
                case "rgb": tl = __skelplayer_timeline(__SKP_T_COLOUR, s * 4, keys, 3, read_rgb, v4); break;
                case "alpha": tl = __skelplayer_timeline(__SKP_T_COLOUR, s * 4 + 3, keys, 1, read_value, v4); break;
                case "twoColor":
                case "rgba2":
                    var both = __skelplayer_timeline(0, 0, keys, 7, read_rgba2, v4);
                    array_push(lines, __skelplayer_columns(both, __SKP_T_DARK, s * 3, 4, 3));
                    tl = __skelplayer_columns(both, __SKP_T_COLOUR, s * 4, 0, 4);
                    sk.slot_has_dark[s] = true;
                    break;
                case "rgb2":
                    var both = __skelplayer_timeline(0, 0, keys, 6, read_rgb2, v4);
                    array_push(lines, __skelplayer_columns(both, __SKP_T_DARK, s * 3, 3, 3));
                    tl = __skelplayer_columns(both, __SKP_T_COLOUR, s * 4, 0, 3);
                    sk.slot_has_dark[s] = true;
                    break;
                default:
                    __skelplayer_warn("animation '" + name + "': the slot timeline '" + kinds[j] + "' is unknown and is left out");
                    tl = undefined;
            }
            if (tl != undefined) array_push(lines, tl);
        }
    }

    // Mesh keys and picture sequences
    var groups = [__skelplayer_get(a, "deform", undefined), __skelplayer_get(a, "attachments", undefined)];
    for (var g = 0; g < 2; g++) {
        names = __skelplayer_names(groups[g]);
        for (i = 0; i < array_length(names); i++) {
            var in_skin = groups[g][$ names[i]], sn = __skelplayer_names(in_skin), si = max(0, __skelplayer_find(sk.skin_index, names[i]));
            for (j = 0; j < array_length(sn); j++) {
                var ds = __skelplayer_slot(sk, sn[j]), in_slot = in_skin[$ sn[j]], at = __skelplayer_names(in_slot);
                for (k = 0; k < array_length(at); k++) {
                    var lists = in_slot[$ at[k]];
                    keys = g == 0 ? lists : __skelplayer_get(lists, "deform", undefined);
                    if (is_array(keys) && array_length(keys)) __skelplayer_read_deform(sk, anim, ds, si, at[k], keys, v4);
                    keys = g == 0 ? undefined : __skelplayer_get(lists, "sequence", undefined);
                    if (is_array(keys) && array_length(keys)) {
                        tl = __skelplayer_timeline(__SKP_T_SEQUENCE, ds, keys, 0, read_none, v4);
                        var delay = 0;
                        for (m = 0; m < array_length(keys); m++) {
                            delay = __skelplayer_num(keys[m], "delay", delay);
                            array_push(tl[3], [string(__skelplayer_get(keys[m], "mode", "hold")), __skelplayer_num(keys[m], "index", 0), delay]);
                        }
                        array_push(tl, __skelplayer_att_id(sk, ds, at[k]), si);
                        array_push(lines, tl);
                    }
                }
            }
        }
    }

    // Draw order
    if (__skelplayer_get(a, "drawOrderFolder", undefined) != undefined) __skelplayer_warn("animation '" + name + "': changes to the order of one folder are left out");
    keys = __skelplayer_get(a, "drawOrder", __skelplayer_get(a, "draworder", undefined));
    if (is_array(keys) && array_length(keys)) {
        tl = __skelplayer_timeline(__SKP_T_ORDER, 0, keys, 0, read_none, v4);
        for (k = 0; k < array_length(keys); k++) array_push(tl[3], __skelplayer_draw_order(sk, __skelplayer_arr(keys[k], "offsets")));
        array_push(lines, tl);
    }

    // Constraints
    part = __skelplayer_get(a, "ik", undefined);
    names = __skelplayer_names(part);
    for (i = 0; i < array_length(names); i++) {
        keys = part[$ names[i]];
        for (j = 0; j < array_length(sk.ik); j++) if (sk.ik[j].name == names[i] && is_array(keys) && array_length(keys)) {
            tl = __skelplayer_timeline(__SKP_T_IK, j, keys, 2, read_mix, v4);
            var flags = [];
            for (k = 0; k < array_length(keys); k++) {
                array_push(flags, __skelplayer_bool(keys[k], "bendPositive", true), __skelplayer_bool(keys[k], "compress", false), __skelplayer_bool(keys[k], "stretch", false));
                tl[4][2 * k] = 0;   // the mix of an IK constraint runs straight from key to key, as in the editor
                tl[4][2 * k + 1] = 0;
            }
            array_push(tl, flags);
            array_push(lines, tl);
        }
    }
    for (j = 0; j < array_length(sk.con); j++) __skelplayer_read_constraint_keys(sk, anim, a, j, v4);

    // Events
    keys = __skelplayer_arr(a, "events");
    for (k = 0; k < array_length(keys); k++) {
        var en = string(__skelplayer_get(keys[k], "name", "")), def = sk.event_defs[$ "k:" + en];
        array_push(anim.event_times, __skelplayer_num(keys[k], "time", 0));
        array_push(anim.events, {
            name: en, time: __skelplayer_num(keys[k], "time", 0), int: __skelplayer_num(keys[k], "int", __skelplayer_num(def, "int", 0)), float: __skelplayer_num(keys[k], "float", __skelplayer_num(def, "float", 0)),
            text: __skelplayer_get(keys[k], "string", __skelplayer_get(def, "string", "")), audio: __skelplayer_get(def, "audio", ""),
            volume: __skelplayer_num(keys[k], "volume", __skelplayer_num(def, "volume", 1)), balance: __skelplayer_num(keys[k], "balance", __skelplayer_num(def, "balance", 0)) });
        anim.duration = max(anim.duration, anim.event_times[k]);
    }
    for (i = 0; i < array_length(lines); i++) anim.duration = max(anim.duration, lines[i][2][lines[i][5] - 1]);
    return anim;
}

/// Mesh keys: the list of offsets of each key is written out in full, so playing only has to mix two lists.
function __skelplayer_read_deform(sk, anim, slot, skin, name, keys, v4) {
    static read_none = function(k, out) {};
    var aid = __skelplayer_att_id(sk, slot, name), att = undefined, row = sk.skins[skin].atts[slot], i, j;
    if (row != undefined && aid < array_length(row) && is_struct(row[aid])) att = row[aid];
    if (att == undefined && sk.skins[0].atts[slot] != undefined && aid < array_length(sk.skins[0].atts[slot]) && is_struct(sk.skins[0].atts[slot][aid])) att = sk.skins[0].atts[slot][aid];
    if (att == undefined) return;
    var tl = __skelplayer_timeline(__SKP_T_DEFORM, slot, keys, 0, read_none, v4), step = array_create(array_length(keys) + 1, 0);
    for (i = 0; i < array_length(keys); i++) {
        var full = array_create(att.floats, 0), v = __skelplayer_arr(keys[i], "vertices"), o = __skelplayer_num(keys[i], "offset", 0);
        for (j = 0; j < array_length(v) && o + j < att.floats; j++) if (o + j >= 0 && is_numeric(v[j])) full[o + j] = real(v[j]);
        array_push(tl[3], full);
        // The curve of a mesh key runs from 0 to 1.
        step[i + 1] = 1;
        __skelplayer_read_curve(keys, i, step, 1, v4, tl[4]);
        step[i + 1] = 0;
    }
    array_push(tl, __skelplayer_deform_id(sk, slot, name), att.floats);
    array_push(anim.lines, tl);
}

/// The order of the slots for a draw order key: the listed slots are moved, the others fill the gaps.
function __skelplayer_draw_order(sk, offsets) {
    var n = sk.slot_count, i, out = array_create(n, -1), rest = [], at = 0, moved = [];
    if (array_length(offsets) == 0) return sk.order;
    for (i = 0; i < array_length(offsets); i++) array_push(moved, [__skelplayer_slot(sk, __skelplayer_get(offsets[i], "slot", "")), __skelplayer_num(offsets[i], "offset", 0)]);
    array_sort(moved, function(a, b) { return a[0] - b[0]; });
    for (i = 0; i < array_length(moved); i++) {
        while (at < moved[i][0]) array_push(rest, at++);
        var to = at + moved[i][1];
        if (to >= 0 && to < n && out[to] == -1) out[to] = at; else array_push(rest, at);
        at++;
    }
    while (at < n) array_push(rest, at++);
    for (i = n - 1; i >= 0; i--) if (out[i] == -1) out[i] = array_pop(rest);
    return out;
}

/// Keys of a transform, path, physics or slider constraint. Each becomes a timeline that writes some of the constraint's values.
function __skelplayer_read_constraint_keys(sk, anim, a, index, v4) {
    static read_transform = function(k, out) { var m = __skelplayer_transform_mix(k); array_push(out, m[0], m[1], m[2], m[3], m[4], m[5]); };
    static read_path = function(k, out) { var m = __skelplayer_path_mix(k); array_push(out, m[0], m[1], m[2]); };
    static read_position = function(k, out) { array_push(out, __skelplayer_num(k, "value", __skelplayer_num(k, "position", __skelplayer_num(k, "spacing", 0)))); };
    static read_value = function(k, out) { array_push(out, __skelplayer_num(k, "value", 0)); };
    static read_value1 = function(k, out) { array_push(out, __skelplayer_num(k, "value", 1)); };
    var c = sk.con[index], i, t;
    switch (c.type) {
        case __SKP_CON_TRANSFORM:
            t = __skelplayer_get(__skelplayer_get(a, "transform", undefined), c.name, undefined);
            __skelplayer_push_keys(anim, index, t, 0, 6, read_transform, v4);
            break;
        case __SKP_CON_PATH:
            t = __skelplayer_get(__skelplayer_get(a, "path", undefined), c.name, undefined);
            __skelplayer_push_keys(anim, index, __skelplayer_get(t, "position", undefined), 0, 1, read_position, v4);
            __skelplayer_push_keys(anim, index, __skelplayer_get(t, "spacing", undefined), 1, 1, read_position, v4);
            __skelplayer_push_keys(anim, index, __skelplayer_get(t, "mix", undefined), 2, 3, read_path, v4);
            break;
        case __SKP_CON_PHYSICS:
            var keys = ["inertia", "strength", "damping", "mass", "wind", "gravity", "mix"], every = __skelplayer_get(a, "physics", undefined);
            t = __skelplayer_get(every, c.name, undefined);
            for (i = 0; i < 7; i++) __skelplayer_push_keys(anim, index, __skelplayer_get(t, keys[i], undefined), i, 1, read_value, v4);
            t = __skelplayer_get(every, "", undefined);
            for (i = 0; i < 7; i++) if (c.shared[i]) __skelplayer_push_keys(anim, index, __skelplayer_get(t, keys[i], undefined), i, 1, read_value, v4);
            break;
        case __SKP_CON_SLIDER:
            t = __skelplayer_get(__skelplayer_get(a, "slider", undefined), c.name, undefined);
            __skelplayer_push_keys(anim, index, __skelplayer_get(t, "time", undefined), 0, 1, read_value, v4);
            __skelplayer_push_keys(anim, index, __skelplayer_get(t, "mix", undefined), 1, 1, read_value1, v4);
            break;
    }
}

function __skelplayer_push_keys(anim, index, keys, first, n, read, v4) {
    if (!is_array(keys) || array_length(keys) == 0) return;
    var tl = __skelplayer_timeline(__SKP_T_CON, index, keys, n, read, v4);
    array_push(tl, first);
    array_push(anim.lines, tl);
}
