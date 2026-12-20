// GMSkelPlayer: state machines. The editor's graph of states picks and mixes the animations from inputs that the game sets.

#macro __SKP_IN_BOOL 0
#macro __SKP_IN_NUMBER 1
#macro __SKP_IN_TRIGGER 2
#macro __SKP_IN_ENUM 3
#macro __SKP_IN_VECTOR 4

#macro __SKP_ST_ANIMATION 0
#macro __SKP_ST_BLEND1D 1
#macro __SKP_ST_BLEND2D 2
#macro __SKP_ST_DIRECT 3
#macro __SKP_ST_EMPTY 4

#macro __SKP_SYNC_PHASE 0
#macro __SKP_SYNC_MARKERS 1
#macro __SKP_SYNC_NONE 2

// ---- playing one --------------------------------------------------------------------------------

/// Hands a character to one of the state machines in its file (the first one if no name is given). False, with a reason, if it can't be played.
function skelplayer_machine_start(ch, name = undefined) {
    if (!__skelplayer_is_ch(ch)) return false;
    var m;
    try {
        m = __skelplayer_machine_get(ch.skeleton, name);
    }
    catch (e) {
        __skelplayer_global().error = is_struct(e) ? e.message : string(e);
        return false;
    }
    skelplayer_stop(ch);
    ch.machine = {
        data: m, values: array_create(m.slots, 0), stamps: array_create(m.slots, -1), updates: 0, started: false, layers: [],
        base: __skelplayer_frame(), sum: __skelplayer_frame(), best: 0
    };
    var i, k;
    for (i = 0; i < array_length(m.inputs); i++) for (k = 0; k < array_length(m.inputs[i].def); k++) ch.machine.values[m.inputs[i].slot + k] = m.inputs[i].def[k];
    for (i = 0; i < array_length(m.layers); i++) array_push(ch.machine.layers, { data: m.layers[i], current: undefined, blend: undefined, last: undefined, before: undefined, last_dt: 0, route: undefined });
    return true;
}

/// Back to playing animations by hand. The pose stays until something else plays.
function skelplayer_machine_stop(ch) {
    if (__skelplayer_is_ch(ch)) ch.machine = undefined;
}

/// Sets an input: true or false, a number, the name of an enum value, or [x, y]. False if there is no such input or the value does not fit.
function skelplayer_machine_set(ch, input, value) {
    var inp = __skelplayer_machine_input(ch, input);
    if (inp == undefined) return false;
    var v = ch.machine.values, s = inp.slot;
    switch (inp.type) {
        case __SKP_IN_BOOL:
            if (!is_bool(value) && !is_numeric(value)) return false;
            v[s] = value ? 1 : 0;
            return true;
        case __SKP_IN_NUMBER:
            if (!is_numeric(value) || is_nan(value) || is_infinity(value)) return false;
            v[s] = __skelplayer_limit(value, inp.lowest, inp.highest);
            return true;
        case __SKP_IN_TRIGGER:
            return value ? skelplayer_machine_fire(ch, input) : false;
        case __SKP_IN_ENUM:
            var i = array_get_index(inp.names, value);
            if (i < 0) return false;
            v[s] = i;
            return true;
    }
    if (!is_array(value) || array_length(value) != 2 || !is_numeric(value[0]) || !is_numeric(value[1])) return false;
    v[s] = value[0];
    v[s + 1] = value[1];
    return true;
}

/// Fires a trigger input. It stays set until the end of the next update.
function skelplayer_machine_fire(ch, input) {
    var inp = __skelplayer_machine_input(ch, input);
    if (inp == undefined || inp.type != __SKP_IN_TRIGGER) return false;
    ch.machine.values[inp.slot] = 1;
    ch.machine.stamps[inp.slot] = ch.machine.updates;
    return true;
}

/// The value of an input, as skelplayer_machine_set takes it, or undefined.
function skelplayer_machine_get(ch, input) {
    var inp = __skelplayer_machine_input(ch, input);
    if (inp == undefined) return undefined;
    var v = ch.machine.values[inp.slot];
    switch (inp.type) {
        case __SKP_IN_BOOL:
        case __SKP_IN_TRIGGER: return v != 0;
        case __SKP_IN_ENUM: return inp.names[v];
        case __SKP_IN_VECTOR: return [v, ch.machine.values[inp.slot + 1]];
    }
    return v;
}

/// Name of the state a layer is in (number or name of the layer), "" if there is none.
function skelplayer_machine_get_state(ch, layer_id = 0) {
    var l = __skelplayer_machine_layer(ch, layer_id);
    if (l == undefined) return "";
    return l.current == undefined ? l.data.states[l.data.entry].name : l.current.state.name;
}

/// The blend a layer is in: { from, to, progress }, or undefined.
function skelplayer_machine_get_transition(ch, layer_id = 0) {
    var l = __skelplayer_machine_layer(ch, layer_id);
    if (l == undefined || l.blend == undefined) return undefined;
    return { from: l.blend.source.state.name, to: l.current.state.name, progress: min(1, l.blend.elapsed / l.blend.duration) };
}

/// Puts a layer in a state (or group) at once, or with a crossfade of `duration` seconds.
function skelplayer_machine_set_state(ch, layer_id, state, duration = 0) {
    var l = __skelplayer_machine_layer(ch, layer_id);
    if (l == undefined) return false;
    var to = __skelplayer_machine_resolve(l.data, state), m = ch.machine;
    if (to < 0) return false;
    l.route = undefined;
    if (!m.started) {
        m.started = true;
        for (var i = 0; i < array_length(m.layers); i++) __skelplayer_machine_enter(ch, m.layers[i], m.layers[i] == l ? to : m.layers[i].data.entry, 0);
        return true;
    }
    __skelplayer_machine_take(ch, l, { index: -1, from: -1, to: to, conditions: [], exit_time: -1, duration: max(0, duration), by_length: false, offset: 0, curve: 0, inertialize: false, markers: false, interrupt: 0,
        ordered: true, again: true, actions: [] });
    return true;
}

/// Walks a layer to a state (or group) along its transitions, the shortest way, without looking at their conditions.
function skelplayer_machine_travel(ch, layer_id, state) {
    var l = __skelplayer_machine_layer(ch, layer_id);
    if (l == undefined) return false;
    var d = l.data, goal = __skelplayer_machine_resolve(d, state), start = l.current == undefined ? d.entry : l.current.state.index;
    if (goal < 0) return false;
    if (start == goal) {
        l.route = undefined;
        return true;
    }
    var came = array_create(array_length(d.states), undefined), queue = [start], head = 0, i, j;
    came[start] = [-1, -1];
    while (head < array_length(queue)) {
        var s = queue[head], st = d.states[s], lists = [d.any];
        head++;
        for (i = 0; i < array_length(st.groups); i++) array_push(lists, d.groups[st.groups[i]].transitions);
        array_push(lists, st.transitions);
        for (i = 0; i < array_length(lists); i++) for (j = 0; j < array_length(lists[i]); j++) {
            var t = lists[i][j], tr = d.transitions[t];
            if ((tr.from < 0 && !tr.again && tr.to == s) || came[tr.to] != undefined) continue;
            came[tr.to] = [s, t];
            if (tr.to == goal) {
                l.route = [];
                for (var at = goal; came[at][0] >= 0; at = came[at][0]) array_insert(l.route, 0, came[at][1]);
                return true;
            }
            array_push(queue, tr.to);
        }
    }
    return false;
}

/// Names of the state machines in a skeleton.
function skelplayer_get_machines(skeleton) {
    var list = __skelplayer_is_sk(skeleton) ? __skelplayer_arr(skeleton.machines, "machines") : [], out = [];
    for (var i = 0; i < array_length(list); i++) array_push(out, string(__skelplayer_get(list[i], "name", "")));
    return out;
}

/// The inputs of a character's machine: a list of { name, type, values }.
function skelplayer_machine_get_inputs(ch) {
    static types = ["bool", "number", "trigger", "enum", "vector2"];
    var out = [];
    if (!__skelplayer_is_ch(ch) || ch.machine == undefined) return out;
    var list = ch.machine.data.inputs;
    for (var i = 0; i < array_length(list); i++) array_push(out, { name: list[i].name, type: types[list[i].type], values: list[i].names });
    return out;
}

// ---- helpers ------------------------------------------------------------------------------------

function __skelplayer_machines_read(sk, raw) {
    sk.machine_cache = {};
    if (raw == undefined) return undefined;
    if (!is_struct(raw)) {
        __skelplayer_warn("'stateMachines' is not an object and is left out");
        return undefined;
    }
    return raw;
}

function __skelplayer_machine_input(ch, name) {
    if (!__skelplayer_is_ch(ch) || ch.machine == undefined) return undefined;
    var i = __skelplayer_find(ch.machine.data.input_index, name);
    return i < 0 ? undefined : ch.machine.data.inputs[i];
}

function __skelplayer_machine_layer(ch, which) {
    if (!__skelplayer_is_ch(ch) || ch.machine == undefined) return undefined;
    var list = ch.machine.layers;
    if (is_string(which)) {
        for (var i = 0; i < array_length(list); i++) if (list[i].data.name == which) return list[i];
        return undefined;
    }
    return is_numeric(which) && which >= 0 && which < array_length(list) ? list[floor(which)] : undefined;
}

function __skelplayer_machine_resolve(d, name) {
    var i;
    for (i = 0; i < array_length(d.states); i++) if (d.states[i].name == name) return i;
    for (i = 0; i < array_length(d.groups); i++) if (d.groups[i].name == name) return d.groups[i].entry;
    return -1;
}

/// clamp, with undefined for "no limit".
function __skelplayer_limit(v, lo, hi) {
    if (lo != undefined && v < lo) return lo;
    if (hi != undefined && v > hi) return hi;
    return v;
}

// ---- reading ------------------------------------------------------------------------------------

/// A machine in the form used for playing, made once for each skeleton. Throws when it can't be played.
function __skelplayer_machine_get(sk, name) {
    var raw = sk.machines, list = __skelplayer_arr(raw, "machines"), i, m = undefined;
    if (array_length(list) == 0) __skelplayer_fail("the skeleton has no state machines");
    if (__skelplayer_num(raw, "version", 1) > 1) __skelplayer_fail("the state machines use format version " + string(__skelplayer_num(raw, "version", 1)) + ", and this player reads version 1");
    for (i = 0; i < array_length(list) && m == undefined; i++) if (name == undefined || __skelplayer_get(list[i], "name", "") == name) m = list[i];
    if (m == undefined) __skelplayer_fail("there is no state machine named '" + string(name) + "'");
    var key = "k:" + string(__skelplayer_get(m, "name", ""));
    if (sk.machine_cache[$ key] == undefined) sk.machine_cache[$ key] = __skelplayer_machine_compile(sk, m, __skelplayer_get(raw, "markers", undefined));
    return sk.machine_cache[$ key];
}

/// Position of a word in a list of allowed words; fails for another word.
function __skelplayer_word(s, key, def, words, what) {
    var v = __skelplayer_get(s, key, def), i = array_get_index(words, v);
    if (i < 0) __skelplayer_fail(what + ": '" + key + "' can't be '" + string(v) + "'");
    return i;
}

function __skelplayer_machine_anim(sk, s, what) {
    var i = __skelplayer_find(sk.anim_index, __skelplayer_get(s, "animation", ""));
    if (i < 0) __skelplayer_fail(what + ": there is no animation '" + string(__skelplayer_get(s, "animation", "")) + "'");
    return i;
}

/// The number of an input named by `key`, or -1 when it is not given.
function __skelplayer_machine_ref(m, s, key, what, kind) {
    var n = __skelplayer_get(s, key, undefined);
    if (n == undefined) return -1;
    var i = __skelplayer_find(m.input_index, n);
    if (i < 0) __skelplayer_fail(what + ": there is no input '" + string(n) + "'");
    if (kind >= 0 && m.inputs[i].type != kind) __skelplayer_fail(what + ": the input '" + string(n) + "' has the wrong type");
    return i;
}

/// A value for an input as the numbers it is stored as.
function __skelplayer_machine_value(inp, v, what) {
    switch (inp.type) {
        case __SKP_IN_BOOL: return [v ? 1 : 0];
        case __SKP_IN_NUMBER: if (is_numeric(v)) return [__skelplayer_limit(v, inp.lowest, inp.highest)]; break;
        case __SKP_IN_ENUM: if (array_get_index(inp.names, v) >= 0) return [array_get_index(inp.names, v)]; break;
        case __SKP_IN_VECTOR: if (is_array(v) && array_length(v) == 2) return [real(v[0]), real(v[1])]; break;
        case __SKP_IN_TRIGGER: return [1];
    }
    __skelplayer_fail(what + ": a value does not fit the input '" + inp.name + "'");
}

function __skelplayer_machine_actions(sk, m, s, on, what) {
    var list = __skelplayer_arr(s, "actions"), out = [];
    for (var i = 0; i < array_length(list); i++) {
        var a = list[i];
        if (on != "" && __skelplayer_get(a, "on", "") != on) continue;
        var kind = __skelplayer_word(a, "type", "", ["setInput", "fire", "event"], what);
        if (kind == 2) {
            var n = string(__skelplayer_get(a, "name", "")), def = sk.event_defs[$ "k:" + n];
            array_push(out, { kind: 2, input: -1, value: [], event: {
                name: n, time: 0, int: __skelplayer_num(a, "int", __skelplayer_num(def, "int", 0)), float: __skelplayer_num(a, "float", __skelplayer_num(def, "float", 0)),
                text: __skelplayer_get(a, "string", __skelplayer_get(def, "string", "")), audio: __skelplayer_get(def, "audio", ""), volume: __skelplayer_num(def, "volume", 1), balance: __skelplayer_num(def, "balance", 0) } });
            continue;
        }
        var inp = __skelplayer_machine_ref(m, a, "input", what, kind == 1 ? __SKP_IN_TRIGGER : -1);
        if (inp < 0) __skelplayer_fail(what + ": an action names no input");
        array_push(out, { kind: kind, input: inp, value: kind == 1 ? [1] : __skelplayer_machine_value(m.inputs[inp], __skelplayer_get(a, "value", undefined), what), event: undefined });
    }
    return out;
}

/// Number of a group in a list of raw groups, or -1.
function __skelplayer_machine_named(list, name) {
    for (var i = 0; i < array_length(list); i++) if (__skelplayer_get(list[i], "name", undefined) == name) return i;
    return -1;
}

function __skelplayer_machine_leaf(groups, states, name, what) {
    for (var guard = 0; guard <= array_length(groups); guard++) {
        var s = __skelplayer_machine_named(states, name);
        if (s >= 0) return s;
        var g = __skelplayer_machine_named(groups, name);
        if (g < 0) break;
        name = __skelplayer_get(groups[g], "entry", "");
    }
    __skelplayer_fail(what + ": there is no state '" + string(name) + "'");
}

function __skelplayer_machine_compile(sk, raw, markers) {
    var what = "state machine '" + string(__skelplayer_get(raw, "name", "")) + "'", list = __skelplayer_arr(raw, "inputs"), i, j, k, d, v;
    var m = { name: __skelplayer_get(raw, "name", ""), inputs: [], input_index: {}, slots: 0, layers: [], markers: [], inertial: false };
    for (i = 0; i < array_length(list); i++) {
        d = list[i];
        var inp = { name: string(__skelplayer_get(d, "name", "")), type: __skelplayer_word(d, "type", "", ["bool", "number", "trigger", "enum", "vector2"], what), slot: m.slots,
            lowest: undefined, highest: undefined, names: [], def: [0] };
        v = __skelplayer_get(d, "default", undefined);
        if (inp.type == __SKP_IN_NUMBER) {
            inp.lowest = __skelplayer_get(d, "min", undefined);
            inp.highest = __skelplayer_get(d, "max", undefined);
        }
        if (inp.type == __SKP_IN_ENUM) inp.names = __skelplayer_arr(d, "values");
        if (inp.type == __SKP_IN_VECTOR) inp.def = [0, 0];
        if (v != undefined && inp.type != __SKP_IN_TRIGGER) inp.def = __skelplayer_machine_value(inp, v, what);
        else if (inp.type == __SKP_IN_NUMBER) inp.def = [__skelplayer_limit(0, inp.lowest, inp.highest)];
        m.slots += inp.type == __SKP_IN_VECTOR ? 2 : 1;
        m.input_index[$ "k:" + inp.name] = i;
        array_push(m.inputs, inp);
    }
    // Markers of each animation, in order of time.
    for (i = 0; i < array_length(sk.anim_names); i++) {
        var mk = __skelplayer_arr(markers, sk.anim_names[i]), row = [];
        for (j = 0; j < array_length(mk); j++) array_push(row, { time: __skelplayer_num(mk[j], "time", 0), name: string(__skelplayer_get(mk[j], "name", "")), at: j });
        array_sort(row, function(a, b) { return a.time != b.time ? sign(a.time - b.time) : a.at - b.at; });
        array_push(m.markers, row);
    }
    list = __skelplayer_arr(raw, "layers");
    if (array_length(list) == 0) __skelplayer_fail(what + " has no layers");
    for (i = 0; i < array_length(list); i++) array_push(m.layers, __skelplayer_machine_layer_read(sk, m, list[i], what));
    return m;
}

function __skelplayer_machine_layer_read(sk, m, l, what) {
    var groups = __skelplayer_arr(l, "groups"), states = __skelplayer_arr(l, "states"), trans = __skelplayer_arr(l, "transitions"), i, j, g, s, t;
    what += ", layer '" + string(__skelplayer_get(l, "name", "")) + "'";
    if (array_length(states) == 0) __skelplayer_fail(what + " has no states");
    var out = { name: string(__skelplayer_get(l, "name", "")), additive: __skelplayer_word(l, "mode", "override", ["override", "additive"], what) == 1, weight: __skelplayer_num(l, "weight", 1),
        weight_input: __skelplayer_machine_ref(m, l, "weightInput", what, __SKP_IN_NUMBER), mask: undefined, entry: 0, states: [], groups: [], transitions: [], any: [] };
    for (i = 0; i < array_length(groups); i++) {
        g = groups[i];
        var up = __skelplayer_get(g, "parent", undefined);
        array_push(out.groups, { name: string(__skelplayer_get(g, "name", "")), parent: up == undefined ? -1 : __skelplayer_machine_named(groups, up), entry: __skelplayer_machine_leaf(groups, states, __skelplayer_get(g, "name", ""), what), transitions: [] });
    }
    for (i = 0; i < array_length(states); i++) array_push(out.states, __skelplayer_machine_state_read(sk, m, states[i], i, groups, out.groups, what));
    out.entry = __skelplayer_machine_leaf(groups, states, __skelplayer_get(l, "entry", ""), what);
    for (i = 0; i < array_length(trans); i++) {
        t = trans[i];
        var name = what + ", transition " + string(i + 1), curve = __skelplayer_get(t, "curve", "linear"), conds = __skelplayer_arr(t, "conditions"), from = __skelplayer_get(t, "from", "");
        var tr = { index: i, from: -2, to: __skelplayer_machine_leaf(groups, states, __skelplayer_get(t, "to", ""), name), conditions: [], exit_time: __skelplayer_num(t, "exitTime", -1), duration: max(0, __skelplayer_num(t, "duration", 0)),
            by_length: __skelplayer_get(t, "durationUnit", "seconds") == "normalized", offset: __skelplayer_num(t, "offset", 0), curve: is_array(curve) ? curve : (curve == "smooth" ? 1 : 0),
            inertialize: __skelplayer_get(t, "mode", "crossfade") == "inertialize", markers: __skelplayer_bool(t, "syncMarkers", false),
            interrupt: __skelplayer_word(t, "interrupt", "none", ["none", "source", "target", "sourceThenTarget", "targetThenSource"], name), ordered: __skelplayer_bool(t, "orderedInterruption", true),
            again: __skelplayer_bool(t, "self", false), actions: __skelplayer_machine_actions(sk, m, t, "", name) };
        if (tr.inertialize) m.inertial = true;
        for (j = 0; j < array_length(conds); j++) array_push(tr.conditions, __skelplayer_machine_condition(m, conds[j], name));
        if (from == "any") {
            tr.from = -1;
            array_push(out.any, i);
        }
        else {
            s = __skelplayer_machine_named(states, from);
            g = __skelplayer_machine_named(groups, from);
            if (g >= 0) array_push(out.groups[g].transitions, i);
            else if (s >= 0) {
                tr.from = s;
                array_push(out.states[s].transitions, i);
            }
            else __skelplayer_fail(name + " starts at '" + string(from) + "', which does not exist");
        }
        array_push(out.transitions, tr);
    }
    var mask = __skelplayer_get(l, "mask", undefined);
    if (is_struct(mask)) {
        var d = __skelplayer_num(mask, "default", 1), by, names;
        out.mask = { bones: array_create(sk.bone_count, d), slots: array_create(sk.slot_count, d), ik: array_create(array_length(sk.ik), d), con: array_create(array_length(sk.con), d) };
        by = __skelplayer_get(mask, "bones", undefined);
        names = __skelplayer_names(by);
        for (i = 0; i < array_length(names); i++) out.mask.bones[__skelplayer_bone(sk, names[i])] = by[$ names[i]];
        by = __skelplayer_get(mask, "slots", undefined);
        names = __skelplayer_names(by);
        for (i = 0; i < array_length(names); i++) out.mask.slots[__skelplayer_slot(sk, names[i])] = by[$ names[i]];
        by = __skelplayer_get(mask, "constraints", undefined);
        for (i = 0; i < array_length(sk.ik); i++) out.mask.ik[i] = __skelplayer_num(by, sk.ik[i].name, d);
        for (i = 0; i < array_length(sk.con); i++) out.mask.con[i] = __skelplayer_num(by, sk.con[i].name, d);
    }
    return out;
}

function __skelplayer_machine_state_read(sk, m, s, index, groups, done, what) {
    what += ", state '" + string(__skelplayer_get(s, "name", "")) + "'";
    var type = __skelplayer_word(s, "type", "", ["animation", "blend1d", "blend2d", "direct", "empty"], what), g = __skelplayer_get(s, "group", undefined), i, p, pts = __skelplayer_arr(s, "points"), guard = 0;
    var st = { name: string(__skelplayer_get(s, "name", "")), index: index, type: type, groups: [], speed: __skelplayer_num(s, "speed", 1), speed_input: __skelplayer_machine_ref(m, s, "speedInput", what, __SKP_IN_NUMBER),
        loop: __skelplayer_bool(s, "loop", true), animation: -1, input: -1, points: [], sync: 0, directional: false, blend: undefined, transitions: [],
        enter: __skelplayer_machine_actions(sk, m, s, "enter", what), leave: __skelplayer_machine_actions(sk, m, s, "exit", what) };
    g = g == undefined ? -1 : __skelplayer_machine_named(groups, g);
    while (g >= 0 && guard <= array_length(groups)) {
        array_insert(st.groups, 0, g);
        g = done[g].parent;
        guard++;
    }
    if (type == __SKP_ST_ANIMATION) st.animation = __skelplayer_machine_anim(sk, s, what);
    if (type == __SKP_ST_ANIMATION || type == __SKP_ST_EMPTY) return st;
    st.sync = __skelplayer_word(s, "sync", type == __SKP_ST_DIRECT ? "none" : "normalized", ["normalized", "markers", "none"], what);
    if (array_length(pts) == 0) __skelplayer_fail(what + " has no points");
    if (type != __SKP_ST_DIRECT) {
        st.input = __skelplayer_machine_ref(m, s, "input", what, type == __SKP_ST_BLEND1D ? __SKP_IN_NUMBER : __SKP_IN_VECTOR);
        if (st.input < 0) __skelplayer_fail(what + " names no input");
    }
    for (i = 0; i < array_length(pts); i++) {
        p = { animation: __skelplayer_machine_anim(sk, pts[i], what), at: __skelplayer_get(pts[i], "at", undefined), input: -1, order: i };
        if (type == __SKP_ST_BLEND1D && !is_numeric(p.at)) __skelplayer_fail(what + " has a point without a position");
        if (type == __SKP_ST_BLEND2D && !(is_array(p.at) && array_length(p.at) == 2)) __skelplayer_fail(what + " has a point without a position");
        if (type == __SKP_ST_DIRECT) {
            p.input = __skelplayer_machine_ref(m, pts[i], "input", what, __SKP_IN_NUMBER);
            if (p.input < 0) __skelplayer_fail(what + " has a point without an input");
        }
        array_push(st.points, p);
    }
    if (type == __SKP_ST_BLEND1D) array_sort(st.points, function(a, b) { return a.at != b.at ? sign(a.at - b.at) : a.order - b.order; });
    if (type == __SKP_ST_BLEND2D) {
        st.directional = __skelplayer_word(s, "mode", "freeform", ["freeform", "directional"], what) == 1;
        st.blend = st.directional ? __skelplayer_directions(st.points) : __skelplayer_triangles(st.points);
    }
    return st;
}

/// [what it reads, slot, comparison, value]. What: 0 the value itself, 1 the second number, 2 the length of a vector.
function __skelplayer_machine_condition(m, c, what) {
    static ops = ["==", "!=", "<", "<=", ">", ">="];
    var i = __skelplayer_machine_ref(m, c, "input", what, -1);
    if (i < 0) __skelplayer_fail(what + ": a condition names no input");
    var inp = m.inputs[i], v = __skelplayer_get(c, "value", undefined);
    switch (inp.type) {
        case __SKP_IN_BOOL: return [0, inp.slot, 0, __skelplayer_bool(c, "value", true) ? 1 : 0];
        case __SKP_IN_TRIGGER: return [0, inp.slot, 0, 1];
        case __SKP_IN_NUMBER: return [0, inp.slot, __skelplayer_word(c, "op", "", ops, what), __skelplayer_num(c, "value", 0)];
        case __SKP_IN_ENUM: v = __skelplayer_machine_value(inp, v, what); return [0, inp.slot, __skelplayer_word(c, "op", "", ops, what), v[0]];
    }
    return [__skelplayer_word(c, "component", "", ["x", "y", "length"], what), inp.slot, __skelplayer_word(c, "op", "", ops, what), __skelplayer_num(c, "value", 0)];
}

// ---- mixing by one input or two -------------------------------------------------------------------

function __skelplayer_cross(a, b, c) {
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
}

/// Delaunay triangles of the points and the edges around them, always in the same order.
function __skelplayer_triangles(points) {
    var n = array_length(points), p = [], i, j, k, e, size = 0, tris = [], edges = [], q;
    for (i = 0; i < n; i++) {
        array_push(p, points[i].at);
        size = max(size, abs(p[i][0] - p[0][0]), abs(p[i][1] - p[0][1]));
    }
    // In units of the whole size, so GameMaker's rounding in comparisons does no harm.
    var f = size > 0 ? 1 / size : 1;
    for (i = 0; i < n; i++) p[i] = [(points[i].at[0] - points[0].at[0]) * f, (points[i].at[1] - points[0].at[1]) * f];
    for (i = 0; i < n; i++) for (j = i + 1; j < n; j++) for (k = j + 1; k < n; k++) {
        var area = __skelplayer_cross(p[i], p[j], p[k]), empty = abs(area) * 1000000 > 1;
        for (e = 0; e < n && empty; e++) {
            if (e == i || e == j || e == k) continue;
            q = p[e];
            var ax = p[i][0] - q[0], ay = p[i][1] - q[1], bx = p[j][0] - q[0], by = p[j][1] - q[1], cx = p[k][0] - q[0], cy = p[k][1] - q[1];
            var inside = (ax * ax + ay * ay) * (bx * cy - cx * by) - (bx * bx + by * by) * (ax * cy - cx * ay) + (cx * cx + cy * cy) * (ax * by - bx * ay);
            if (inside * (area < 0 ? -1 : 1) * 1000000 > 1) empty = false;
        }
        for (e = 0; e < array_length(tris) && empty; e++) if (__skelplayer_overlap(p, tris[e], [i, j, k])) empty = false;
        if (empty) array_push(tris, [i, j, k]);
    }
    if (array_length(tris)) {
        var seen = array_create(n * n, 0), order = [];
        for (i = 0; i < array_length(tris); i++) for (j = 0; j < 3; j++) {
            var a = tris[i][j == 1 ? 1 : 0], b = tris[i][j == 0 ? 1 : 2];
            if (seen[a * n + b] == 0) array_push(order, [a, b]);
            seen[a * n + b]++;
        }
        for (i = 0; i < array_length(order); i++) if (seen[order[i][0] * n + order[i][1]] == 1) array_push(edges, order[i]);
    }
    else if (n >= 2) {
        // All on one line: joined in order along it.
        var far = 0, best = 0, along = [];
        for (i = 1; i < n; i++) if (sqr(p[i][0]) + sqr(p[i][1]) > best) {
            best = sqr(p[i][0]) + sqr(p[i][1]);
            far = i;
        }
        for (i = 0; i < n; i++) array_push(along, [p[i][0] * p[far][0] + p[i][1] * p[far][1], i]);
        array_sort(along, function(a, b) { return a[0] != b[0] ? sign(a[0] - b[0]) : a[1] - b[1]; });
        for (i = 0; i + 1 < n; i++) if (along[i + 1][0] > along[i][0]) array_push(edges, [along[i][1], along[i + 1][1]]);
    }
    return { tris: tris, edges: edges };
}

/// Whether two triangles overlap: crossing edges, or the middle of one inside the other.
function __skelplayer_overlap(p, s, t) {
    var i, j;
    for (i = 0; i < 3; i++) for (j = 0; j < 3; j++) {
        var a = p[s[i]], b = p[s[(i + 1) mod 3]], c = p[t[j]], d = p[t[(j + 1) mod 3]];
        var d1 = __skelplayer_cross(a, b, c) * 1000000, d2 = __skelplayer_cross(a, b, d) * 1000000, d3 = __skelplayer_cross(c, d, a) * 1000000, d4 = __skelplayer_cross(c, d, b) * 1000000;
        if (((d1 > 1 && d2 < -1) || (d1 < -1 && d2 > 1)) && ((d3 > 1 && d4 < -1) || (d3 < -1 && d4 > 1))) return true;
    }
    return __skelplayer_middle_inside(p, s, t) || __skelplayer_middle_inside(p, t, s);
}

function __skelplayer_middle_inside(p, s, t) {
    var a = p[s[0]], b = p[s[1]], c = p[s[2]], m = [(p[t[0]][0] + p[t[1]][0] + p[t[2]][0]) / 3, (p[t[0]][1] + p[t[1]][1] + p[t[2]][1]) / 3], f = __skelplayer_cross(a, b, c) < 0 ? -1000000 : 1000000;
    return __skelplayer_cross(a, b, m) * f > 1 && __skelplayer_cross(b, c, m) * f > 1 && __skelplayer_cross(c, a, m) * f > 1;
}

function __skelplayer_direction(xx, yy) {
    var a = (arctan2(yy, xx) * __SKP_DEG);
    return a < 0 ? a + 360 : a;
}

function __skelplayer_directions(points) {
    var origin = -1, dirs = [], i, p;
    for (i = 0; i < array_length(points); i++) {
        p = points[i].at;
        if (origin < 0 && p[0] == 0 && p[1] == 0) origin = i;
        else array_push(dirs, [i, __skelplayer_direction(p[0], p[1]), sqrt(p[0] * p[0] + p[1] * p[1])]);
    }
    array_sort(dirs, function(a, b) { return a[1] != b[1] ? sign(a[1] - b[1]) : a[0] - b[0]; });
    return { origin: origin, dirs: dirs };
}

/// The weight of each point of a blend state, from the inputs now.
function __skelplayer_machine_weigh(mc, track) {
    var st = track.state, w = track.weights, n = array_length(w), i, v, p = st.points, d = mc.data;
    for (i = 0; i < n; i++) w[i] = 0;
    if (st.type == __SKP_ST_BLEND1D) {
        v = mc.values[d.inputs[st.input].slot];
        if (v <= p[0].at) { w[0] = 1; return; }
        if (v >= p[n - 1].at) { w[n - 1] = 1; return; }
        for (i = 0; i < n - 1; i++) {
            if (v == p[i].at) { w[i] = 1; return; }
            if (v < p[i + 1].at) {
                w[i + 1] = (v - p[i].at) / (p[i + 1].at - p[i].at);
                w[i] = 1 - w[i + 1];
                return;
            }
        }
        w[n - 1] = 1;
        return;
    }
    if (st.type == __SKP_ST_DIRECT) {
        var sum = 0;
        for (i = 0; i < n; i++) {
            w[i] = clamp(mc.values[d.inputs[p[i].input].slot], 0, 1);
            sum += w[i];
        }
        if (sum > 1) for (i = 0; i < n; i++) w[i] /= sum;
        return;
    }
    if (st.type != __SKP_ST_BLEND2D) return;
    var s = d.inputs[st.input].slot, xx = mc.values[s], yy = mc.values[s + 1], b = st.blend, t, len;
    if (st.directional) {
        var dirs = b.dirs, m = array_length(dirs), k = m - 1;
        len = sqrt(xx * xx + yy * yy);
        if (m == 0 || (len == 0 && b.origin >= 0)) {
            w[max(0, b.origin)] = 1;
            return;
        }
        var a = __skelplayer_direction(xx, yy);
        for (i = 0; i < m; i++) if (dirs[i][1] <= a) k = i;
        var from = dirs[k], to = dirs[(k + 1) mod m];
        t = 0;
        if (m > 1) {
            var span = to[1] - from[1], gone = a - from[1];
            if (span <= 0) span += 360;
            if (gone < 0) gone += 360;
            t = min(1, gone / span);
        }
        var r = (1 - t) * from[2] + t * to[2], reach = b.origin >= 0 && r > 0 ? min(1, len / r) : 1;
        w[from[0]] += reach * (1 - t);
        w[to[0]] += reach * t;
        if (b.origin >= 0) w[b.origin] += 1 - reach;
        return;
    }
    for (i = 0; i < array_length(b.tris); i++) {
        var tri = b.tris[i], pa = p[tri[0]].at, pb = p[tri[1]].at, pc = p[tri[2]].at, det = (pb[1] - pc[1]) * (pa[0] - pc[0]) + (pc[0] - pb[0]) * (pa[1] - pc[1]);
        var l1 = ((pb[1] - pc[1]) * (xx - pc[0]) + (pc[0] - pb[0]) * (yy - pc[1])) / det, l2 = ((pc[1] - pa[1]) * (xx - pc[0]) + (pa[0] - pc[0]) * (yy - pc[1])) / det, l3 = 1 - l1 - l2;
        if (l1 * 1000000 >= 0 && l2 * 1000000 >= 0 && l3 * 1000000 >= 0) {
            l1 = max(0, l1);
            l2 = max(0, l2);
            l3 = max(0, l3);
            len = l1 + l2 + l3;
            w[tri[0]] = l1 / len;
            w[tri[1]] = l2 / len;
            w[tri[2]] = l3 / len;
            return;
        }
    }
    if (array_length(b.edges) == 0) {
        w[0] = 1;
        return;
    }
    // Outside: the nearest place on the edge.
    var best = -1, pick = undefined, at = 0;
    for (i = 0; i < array_length(b.edges); i++) {
        var e = b.edges[i], ea = p[e[0]].at, eb = p[e[1]].at, dx = eb[0] - ea[0], dy = eb[1] - ea[1], dist;
        t = clamp(((xx - ea[0]) * dx + (yy - ea[1]) * dy) / (dx * dx + dy * dy), 0, 1);
        dist = sqr(ea[0] + dx * t - xx) + sqr(ea[1] + dy * t - yy);
        if (best < 0 || dist < best) {
            best = dist;
            pick = e;
            at = t;
        }
    }
    w[pick[0]] += 1 - at;
    w[pick[1]] += at;
}

// ---- clocks -------------------------------------------------------------------------------------

/// The point with the largest weight, or -1.
function __skelplayer_heaviest(w) {
    var best = -1;
    for (var i = 0; i < array_length(w); i++) if (w[i] > 0 && (best < 0 || (w[i] - w[best]) * __SKP_EXACT > 0)) best = i;
    return best;
}

/// Length of a playing state in seconds: that of its animation, or the weighted average of its points.
function __skelplayer_machine_length(sk, track) {
    var st = track.state, sum = 0, every = 0;
    if (st.type == __SKP_ST_ANIMATION) return sk.anims[st.animation].duration;
    for (var i = 0; i < array_length(st.points); i++) if (track.weights[i] > 0) {
        sum += track.weights[i] * sk.anims[st.points[i].animation].duration;
        every += track.weights[i];
    }
    return every > 0 ? sum / every : 0;
}

function __skelplayer_machine_seek(ch, track, n) {
    var st = track.state, sk = ch.skeleton, i;
    track.phase = n;
    track.last_phase = n;
    track.time = n * __skelplayer_machine_length(sk, track);
    track.last_time = track.time;
    if (array_length(st.points) && st.sync != __SKP_SYNC_PHASE) {
        for (i = 0; i < array_length(st.points); i++) track.times[i] = n * sk.anims[st.points[i].animation].duration;
        if (st.sync == __SKP_SYNC_MARKERS) __skelplayer_machine_align(ch, track);
        array_copy(track.last_times, 0, track.times, 0, array_length(track.times));
    }
    track.n0 = n;
    track.n1 = n;
}

function __skelplayer_machine_advance(ch, track, dt) {
    var st = track.state, mc = ch.machine, i, len;
    __skelplayer_machine_weigh(mc, track);
    var move = dt * (st.speed_input < 0 ? st.speed : st.speed * mc.values[mc.data.inputs[st.speed_input].slot]);
    track.n0 = track.n1;
    track.last_time = track.time;
    track.last_phase = track.phase;
    track.time += move;
    len = __skelplayer_machine_length(ch.skeleton, track);
    if (array_length(st.points) && st.sync == __SKP_SYNC_PHASE) {
        if (len > 0) track.phase += move / len;
        track.n1 = len > 0 ? track.phase : 1;
        return;
    }
    for (i = 0; i < array_length(st.points); i++) {
        track.last_times[i] = track.times[i];
        track.times[i] += move;
    }
    if (array_length(st.points) && st.sync == __SKP_SYNC_MARKERS) __skelplayer_machine_align(ch, track);
    track.n1 = len > 0 ? track.time / len : 1;
}

/// The animation a track follows: [animation, time, point], or undefined.
function __skelplayer_machine_leader(sk, track) {
    var st = track.state;
    if (st.type == __SKP_ST_ANIMATION) return [st.animation, track.time, -1];
    var i = __skelplayer_heaviest(track.weights);
    if (i < 0) return undefined;
    var a = st.points[i].animation;
    return [a, st.sync == __SKP_SYNC_PHASE ? track.phase * sk.anims[a].duration : track.times[i], i];
}

function __skelplayer_machine_wrap_time(anim, time, loop) {
    var d = anim.duration;
    return loop && d > 0 ? __skelplayer_loop_time(time, d) : clamp(time, 0, d);
}

/// Between which markers an animation is: [name of the last one, how far to the next], or undefined.
function __skelplayer_machine_marker(ch, a, time, loop) {
    var list = ch.machine.data.markers[a], n = array_length(list), anim = ch.skeleton.anims[a], k = -1, i, from, to;
    if (n == 0) return undefined;
    var t = __skelplayer_machine_wrap_time(anim, time, loop), d = anim.duration;
    for (i = 0; i < n; i++) if ((list[i].time - t) * __SKP_EXACT <= 0) k = i;
    if (k < 0) {
        if (!loop) return undefined;
        k = n - 1;
        from = list[k].time - d;
        to = list[0].time;
    }
    else {
        from = list[k].time;
        to = k + 1 < n ? list[k + 1].time : (loop ? list[0].time + d : d);
    }
    return [list[k].name, to > from ? (t - from) / (to - from) : 0];
}

/// The time of an animation at such a place, or undefined.
function __skelplayer_machine_marker_time(ch, a, place, loop) {
    var list = ch.machine.data.markers[a], n = array_length(list), d = ch.skeleton.anims[a].duration;
    for (var i = 0; i < n; i++) if (list[i].name == place[0]) {
        var from = list[i].time, to = i + 1 < n ? list[i + 1].time : (loop ? list[0].time + d : d);
        return from + place[1] * (to - from);
    }
    return undefined;
}

function __skelplayer_machine_sync(ch, from, track) {
    var a = __skelplayer_machine_leader(ch.skeleton, from), b = __skelplayer_machine_leader(ch.skeleton, track);
    if (a == undefined || b == undefined) return;
    var place = __skelplayer_machine_marker(ch, a[0], a[1], from.state.loop);
    if (place == undefined) return;
    var time = __skelplayer_machine_marker_time(ch, b[0], place, track.state.loop), d = ch.skeleton.anims[b[0]].duration;
    if (time != undefined && d > 0) __skelplayer_machine_seek(ch, track, time / d);
}

/// With sync "markers", every point of a blend follows the heaviest one from marker to marker.
function __skelplayer_machine_align(ch, track) {
    var lead = __skelplayer_machine_leader(ch.skeleton, track), st = track.state;
    if (lead == undefined) return;
    var d = ch.skeleton.anims[lead[0]].duration, place = __skelplayer_machine_marker(ch, lead[0], lead[1], st.loop);
    for (var i = 0; i < array_length(st.points); i++) {
        if (i == lead[2]) continue;
        var a = st.points[i].animation, time = place == undefined ? undefined : __skelplayer_machine_marker_time(ch, a, place, st.loop);
        track.times[i] = time ?? (d > 0 ? lead[1] / d * ch.skeleton.anims[a].duration : 0);
    }
}

// ---- moving on ------------------------------------------------------------------------------------

function __skelplayer_machine_weight(mc, l) {
    var d = l.data;
    return d.weight_input < 0 ? d.weight : d.weight * clamp(mc.values[mc.data.inputs[d.weight_input].slot], 0, 1);
}

/// Notes a message for the character's callbacks, which run when the pose is ready.
function __skelplayer_machine_note(ch, kind, l, from, to) {
    array_push(ch.notes, [kind, { machine: true, layer_name: l.data.name, state: from, to: to, name: from, track: -1 }]);
}

function __skelplayer_machine_event(ch, l, state, ev, count) {
    array_push(ch.notes, ["event", { machine: true, layer_name: l.data.name, state: state, name: ev.name, time: ev.time, int: ev.int, float: ev.float, text: ev.text, audio: ev.audio, volume: ev.volume, balance: ev.balance, loop: count, track: -1 }]);
}

function __skelplayer_machine_act(ch, l, actions, state) {
    var mc = ch.machine;
    for (var i = 0; i < array_length(actions); i++) {
        var a = actions[i];
        if (a.kind == 2) {
            __skelplayer_machine_event(ch, l, state, a.event, 0);
            continue;
        }
        var s = mc.data.inputs[a.input].slot;
        for (var k = 0; k < array_length(a.value); k++) mc.values[s + k] = a.value[k];
        if (a.kind == 1) mc.stamps[s] = mc.updates + 1;   // fired during this update: set until the end of the next one
    }
}

function __skelplayer_machine_enter(ch, l, state, offset) {
    var st = l.data.states[state], n = array_length(st.points);
    var track = { state: st, time: 0, last_time: 0, phase: 0, last_phase: 0, times: array_create(n, 0), last_times: array_create(n, 0), weights: array_create(n, 0), n0: 0, n1: 0, fresh: true };
    __skelplayer_machine_weigh(ch.machine, track);
    __skelplayer_machine_seek(ch, track, offset);
    l.current = track;
    __skelplayer_machine_note(ch, "enter", l, st.name, "");
    __skelplayer_machine_act(ch, l, st.enter, st.name);
    return track;
}

function __skelplayer_machine_leave(ch, l, st) {
    __skelplayer_machine_note(ch, "leave", l, st.name, "");
    __skelplayer_machine_act(ch, l, st.leave, st.name);
}

function __skelplayer_machine_take(ch, l, tr) {
    var from = l.current, old = l.blend;
    if (old != undefined) {
        l.blend = undefined;
        __skelplayer_machine_note(ch, "blend_end", l, old.source.state.name, from.state.name);
        __skelplayer_machine_leave(ch, l, old.source.state);
    }
    var to = l.data.states[tr.to];
    __skelplayer_machine_note(ch, "blend_start", l, from.state.name, to.name);
    __skelplayer_machine_act(ch, l, tr.actions, from.state.name);
    var duration = tr.by_length ? tr.duration * __skelplayer_machine_length(ch.skeleton, from) : tr.duration;
    var track = __skelplayer_machine_enter(ch, l, tr.to, tr.offset);
    if (tr.markers) __skelplayer_machine_sync(ch, from, track);
    if (duration > 0) {
        l.blend = { tr: tr, source: from, elapsed: 0, duration: duration, frozen: tr.inertialize || old != undefined, frame: undefined, inertia: undefined };
        // An interrupted blend goes on from the pose it had reached.
        if (!tr.inertialize && old != undefined && l.last != undefined) l.blend.frame = __skelplayer_frame_copy(l.last, __skelplayer_frame());
        return;
    }
    __skelplayer_machine_note(ch, "blend_end", l, from.state.name, to.name);
    __skelplayer_machine_leave(ch, l, from.state);
}

function __skelplayer_machine_exit_met(tr, track) {
    var e = tr.exit_time;
    if (e < 0) return true;
    if (track.state.loop && e < 1) return floor(track.n0 - e) < floor(track.n1 - e);
    return (track.n1 - e) * __SKP_EXACT >= 0;
}

function __skelplayer_machine_can(mc, tr, state, track) {
    if (tr.from < 0 && !tr.again && tr.to == state.index) return false;
    for (var i = 0; i < array_length(tr.conditions); i++) {
        var c = tr.conditions[i], v = mc.values[c[1]], ok = false;
        if (c[0] == 1) v = mc.values[c[1] + 1];
        else if (c[0] == 2) v = sqrt(sqr(v) + sqr(mc.values[c[1] + 1]));
        switch (c[2]) {
            case 0: ok = v == c[3]; break;
            case 1: ok = v != c[3]; break;
            case 2: ok = v < c[3]; break;
            case 3: ok = v <= c[3]; break;
            case 4: ok = v > c[3]; break;
            case 5: ok = v >= c[3]; break;
        }
        if (!ok) return false;
    }
    return __skelplayer_machine_exit_met(tr, track);
}

function __skelplayer_machine_check(mc, l, list, track, limit) {
    for (var i = 0; i < limit; i++) {
        var tr = l.data.transitions[list[i]];
        if (l.blend != undefined && tr.index == l.blend.tr.index) continue;
        if (__skelplayer_machine_can(mc, tr, l.current.state, track)) return tr;
    }
    return undefined;
}

function __skelplayer_machine_choose(mc, l) {
    var d = l.data, now = l.current, st = now.state, b = l.blend, found = __skelplayer_machine_check(mc, l, d.any, now, array_length(d.any)), i;
    if (found != undefined) return found;
    if (b == undefined) {
        for (i = 0; i < array_length(st.groups); i++) {
            var list = d.groups[st.groups[i]].transitions;
            found = __skelplayer_machine_check(mc, l, list, now, array_length(list));
            if (found != undefined) return found;
        }
        return __skelplayer_machine_check(mc, l, st.transitions, now, array_length(st.transitions));
    }
    // During a blend, only what its interruption setting allows: 1 source, 2 target, 3 source then target, 4 target then source.
    var how = b.tr.interrupt;
    if (how == 0) return undefined;
    for (i = 0; i < 2 && found == undefined; i++) {
        var source = (how == 1 || how == 3) == (i == 0);
        if (i == 1 && how < 3) break;
        if (!source) found = __skelplayer_machine_check(mc, l, st.transitions, now, array_length(st.transitions));
        else if (!b.frozen) {
            var from = b.source.state.transitions, at = array_get_index(from, b.tr.index);
            found = __skelplayer_machine_check(mc, l, from, b.source, b.tr.ordered && at >= 0 ? at : array_length(from));
        }
    }
    return found;
}

function __skelplayer_machine_fire_events(ch, l, track) {
    var st = track.state, fresh = track.fresh, a, from, to, i, e;
    track.fresh = false;
    if (st.type == __SKP_ST_ANIMATION) {
        a = st.animation;
        from = track.last_time;
        to = track.time;
    }
    else {
        i = __skelplayer_heaviest(track.weights);
        if (i < 0) return;
        a = st.points[i].animation;
        if (st.sync != __SKP_SYNC_PHASE) {
            from = track.last_times[i];
            to = track.times[i];
        }
        else {
            from = track.last_phase * ch.skeleton.anims[a].duration;
            to = track.phase * ch.skeleton.anims[a].duration;
        }
    }
    var anim = ch.skeleton.anims[a], n = array_length(anim.events), d = anim.duration, times = anim.event_times;
    if (n == 0 || (to - from) * __SKP_EXACT < 0) return;
    var first = 0, last = 0, looped = st.loop && d > 0, t0, t1, with_start;
    if (looped) {
        first = floor(max(from, 0) / d);
        last = floor(to / d);
    }
    for (var loop = first; loop <= last; loop++) {
        t0 = loop == first ? from - loop * d : 0;
        t1 = loop == last ? to - loop * d : d;
        with_start = loop == first ? fresh : true;
        if (!looped) t1 = min(to, d);
        for (i = 0; i < n; i++) {
            e = (times[i] - t0) * __SKP_EXACT;
            if ((e > 0 || (with_start && e == 0)) && (times[i] - t1) * __SKP_EXACT <= 0) __skelplayer_machine_event(ch, l, st.name, anim.events[i], loop);
        }
    }
}

function __skelplayer_machine_update(ch, dt) {
    var mc = ch.machine, i, l, b, tr;
    if (!mc.started) {
        mc.started = true;
        for (i = 0; i < array_length(mc.layers); i++) __skelplayer_machine_enter(ch, mc.layers[i], mc.layers[i].data.entry, 0);
    }
    for (i = 0; i < array_length(mc.layers); i++) {
        l = mc.layers[i];
        b = l.blend;
        __skelplayer_machine_advance(ch, l.current, dt);
        if (b != undefined) {
            b.elapsed += dt;
            if (!b.frozen) __skelplayer_machine_advance(ch, b.source, dt);
        }
        if (__skelplayer_machine_weight(mc, l) > 0) {
            if (b != undefined && !b.frozen) __skelplayer_machine_fire_events(ch, l, b.source);
            __skelplayer_machine_fire_events(ch, l, l.current);
        }
        else {
            if (b != undefined) b.source.fresh = false;
            l.current.fresh = false;
        }
        if (b != undefined && (b.elapsed - b.duration) * __SKP_EXACT >= 0) {
            l.blend = undefined;
            __skelplayer_machine_note(ch, "blend_end", l, b.source.state.name, l.current.state.name);
            __skelplayer_machine_leave(ch, l, b.source.state);
        }
        if (l.route != undefined) {
            tr = l.data.transitions[l.route[0]];
            if (l.blend == undefined && __skelplayer_machine_exit_met(tr, l.current)) {
                array_delete(l.route, 0, 1);
                if (array_length(l.route) == 0) l.route = undefined;
                __skelplayer_machine_take(ch, l, tr);
            }
        }
        else {
            tr = __skelplayer_machine_choose(mc, l);
            if (tr != undefined) __skelplayer_machine_take(ch, l, tr);
        }
    }
    for (i = 0; i < array_length(mc.stamps); i++) if (mc.stamps[i] >= 0 && mc.stamps[i] <= mc.updates) {
        mc.values[i] = 0;
        mc.stamps[i] = -1;
    }
    mc.updates++;
}

// ---- poses on poses -------------------------------------------------------------------------------

/// Room for everything an animation can change. The fields have the names they have in a character, so either can be read.
function __skelplayer_frame() {
    return { loc: [], inh: [], att: [], col: [], dark: [], order: [], seq: [], deform: [], ik: [], con: [], deform_used: false, seq_used: false };
}

function __skelplayer_frame_copy(from, to) {
    static lists = function(a, b) {
        array_copy(b, 0, a, 0, array_length(a));
    };
    var i;
    lists(from.loc, to.loc);
    lists(from.inh, to.inh);
    lists(from.att, to.att);
    lists(from.col, to.col);
    lists(from.dark, to.dark);
    lists(from.seq, to.seq);
    lists(from.ik, to.ik);
    to.order = from.order;
    to.seq_used = from.seq_used;
    for (i = 0; i < array_length(from.con); i++) {
        if (i >= array_length(to.con)) to.con[i] = [];
        lists(from.con[i], to.con[i]);
    }
    if (from.deform_used || to.deform_used || array_length(to.deform) != array_length(from.deform)) {
        for (i = 0; i < array_length(from.deform); i++) {
            var d = from.deform[i];
            if (is_array(d)) {
                var c = array_create(array_length(d), 0);
                lists(d, c);
                d = c;
            }
            to.deform[i] = d;
        }
    }
    to.deform_used = from.deform_used;
    return to;
}

/// Adds w * (from - base) to the sum of a layer. Things that can't be mixed come from the heaviest part.
function __skelplayer_mix_add(mc, from, w) {
    if (w <= 0) return;
    static part = function(r, s, b, w, n) {
        for (var i = 0; i < n; i++) r[i] += w * (s[i] - b[i]);
    };
    static take = function(from, to) {
        array_copy(to, 0, from, 0, array_length(from));
    };
    var b = mc.base, r = mc.sum, i, j, n;
    part(r.loc, from.loc, b.loc, w, array_length(r.loc));
    part(r.col, from.col, b.col, w, array_length(r.col));
    part(r.dark, from.dark, b.dark, w, array_length(r.dark));
    for (i = 0; i < array_length(r.ik); i += 5) {
        r.ik[i] += w * (from.ik[i] - b.ik[i]);
        r.ik[i + 1] += w * (from.ik[i + 1] - b.ik[i + 1]);
    }
    for (i = 0; i < array_length(r.con); i++) part(r.con[i], from.con[i], b.con[i], w, array_length(r.con[i]));
    if (from.deform_used || b.deform_used) {
        r.deform_used = true;
        for (i = 0; i < array_length(from.deform); i++) {
            var fd = from.deform[i], bd = b.deform[i], rd = r.deform[i];
            if (fd == undefined && bd == undefined) continue;
            n = array_length(fd ?? bd);
            if (rd == undefined) {
                rd = array_create(n, 0);
                r.deform[i] = rd;
            }
            for (j = 0; j < n; j++) rd[j] += w * ((fd == undefined ? 0 : fd[j]) - (bd == undefined ? 0 : bd[j]));
        }
    }
    if ((w - mc.best) * __SKP_EXACT > 0) {
        mc.best = w;
        take(from.inh, r.inh);
        take(from.att, r.att);
        take(from.seq, r.seq);
        r.order = from.order;
        r.seq_used = from.seq_used;
        for (i = 0; i < array_length(r.ik); i += 5) for (j = 2; j < 5; j++) r.ik[i + j] = from.ik[i + j];
    }
}

/// Puts a layer's sum into the character, by the weight of the layer and its mask.
function __skelplayer_mix_write(ch, mc, weight, mask) {
    var b = mc.base, r = mc.sum, i, j, k, o;
    for (i = 0; i < ch.skeleton.bone_count; i++) {
        k = mask == undefined ? weight : weight * mask.bones[i];
        o = i * 7;
        for (j = o; j < o + 7; j++) ch.loc[j] = b.loc[j] + k * (r.loc[j] - b.loc[j]);
        ch.inh[i] = (k - 0.5) * __SKP_EXACT >= 0 ? r.inh[i] : b.inh[i];
    }
    for (i = 0; i < ch.skeleton.slot_count; i++) {
        k = mask == undefined ? weight : weight * mask.slots[i];
        for (j = i * 4; j < i * 4 + 4; j++) ch.col[j] = b.col[j] + k * (r.col[j] - b.col[j]);
        for (j = i * 3; j < i * 3 + 3; j++) ch.dark[j] = b.dark[j] + k * (r.dark[j] - b.dark[j]);
        ch.att[i] = (k - 0.5) * __SKP_EXACT >= 0 ? r.att[i] : b.att[i];
        ch.seq[i] = (k - 0.5) * __SKP_EXACT >= 0 ? r.seq[i] : b.seq[i];
    }
    ch.seq_used = r.seq_used || b.seq_used;
    ch.order = (weight - 0.5) * __SKP_EXACT >= 0 ? r.order : b.order;
    ch.deform_used = r.deform_used || b.deform_used;
    if (ch.deform_used) for (i = 0; i < array_length(ch.deform); i++) {
        var rd = r.deform[i], bd = b.deform[i];
        if (rd == undefined && bd == undefined) {
            ch.deform[i] = undefined;
            continue;
        }
        o = ch.skeleton.deform_slot[i];
        k = mask == undefined ? weight : weight * mask.slots[o];
        var n = array_length(rd ?? bd), out = __skelplayer_deform_space(ch, i, n);
        for (j = 0; j < n; j++) {
            var bv = bd == undefined ? 0 : bd[j];
            out[j] = bv + k * ((rd == undefined ? 0 : rd[j]) - bv);
        }
        ch.deform[i] = out;
    }
    for (i = 0; i * 5 < array_length(ch.ik); i++) {
        k = mask == undefined ? weight : weight * mask.ik[i];
        o = i * 5;
        ch.ik[o] = b.ik[o] + k * (r.ik[o] - b.ik[o]);
        ch.ik[o + 1] = b.ik[o + 1] + k * (r.ik[o + 1] - b.ik[o + 1]);
        for (j = o + 2; j < o + 5; j++) ch.ik[j] = (k - 0.5) * __SKP_EXACT >= 0 ? r.ik[j] : b.ik[j];
    }
    for (i = 0; i < array_length(ch.con); i++) {
        k = mask == undefined ? weight : weight * mask.con[i];
        for (j = 0; j < array_length(ch.con[i]); j++) ch.con[i][j] = b.con[i][j] + k * (r.con[i][j] - b.con[i][j]);
    }
}

/// Adds the animations of a playing state to the layer's sum.
function __skelplayer_machine_play(ch, track, a, additive) {
    if (a <= 0) return;
    var st = track.state, mc = ch.machine, sk = ch.skeleton, anim;
    if (st.type == __SKP_ST_ANIMATION) {
        anim = sk.anims[st.animation];
        __skelplayer_frame_copy(mc.base, ch);
        __skelplayer_apply(ch, anim, __skelplayer_machine_wrap_time(anim, track.time, st.loop), 1, additive, ch.loc);
        __skelplayer_mix_add(mc, ch, a);
        return;
    }
    for (var i = 0; i < array_length(st.points); i++) {
        if (track.weights[i] <= 0) continue;
        anim = sk.anims[st.points[i].animation];
        var time = st.sync == __SKP_SYNC_PHASE ? track.phase * anim.duration : track.times[i];
        __skelplayer_frame_copy(mc.base, ch);
        __skelplayer_apply(ch, anim, __skelplayer_machine_wrap_time(anim, time, st.loop), 1, additive, ch.loc);
        __skelplayer_mix_add(mc, ch, a * track.weights[i]);
    }
}

/// Sets the character's animated pose from its machine. `dt` is the time since the last pose.
function __skelplayer_machine_pose(ch, dt) {
    var mc = ch.machine, i, l, b, w, additive, t, anim;
    for (i = 0; i < array_length(mc.layers); i++) {
        l = mc.layers[i];
        if (l.current == undefined) continue;
        additive = l.data.additive;
        b = l.blend;
        w = __skelplayer_machine_weight(mc, l);
        if (b == undefined && !mc.data.inertial && l.data.mask == undefined && w >= 1 && l.current.state.type == __SKP_ST_ANIMATION) {
            // One animation over everything: no mixing needed.
            anim = ch.skeleton.anims[l.current.state.animation];
            __skelplayer_apply(ch, anim, __skelplayer_machine_wrap_time(anim, l.current.time, l.current.state.loop), 1, additive, ch.loc);
            l.last = undefined;
            continue;
        }
        __skelplayer_frame_copy(ch, mc.base);
        __skelplayer_frame_copy(ch, mc.sum);
        mc.best = 0;
        if (b != undefined && b.tr.inertialize) {
            __skelplayer_machine_play(ch, l.current, 1, additive);
            b.inertia ??= __skelplayer_inertia(mc.sum, l.last, l.before, l.last_dt, b.duration);
            __skelplayer_inertia_add(b.inertia, mc.sum, b.elapsed);
        }
        else if (b != undefined) {
            t = clamp(b.elapsed / b.duration, 0, 1);
            if (is_array(b.tr.curve)) t = __skelplayer_bezier(b.tr.curve[0], b.tr.curve[1], b.tr.curve[2], b.tr.curve[3], t);
            else if (b.tr.curve == 1) t = t * t * (3 - 2 * t);
            if (!b.frozen) __skelplayer_machine_play(ch, b.source, 1 - t, additive);
            else if (b.frame != undefined) __skelplayer_mix_add(mc, b.frame, 1 - t);
            __skelplayer_machine_play(ch, l.current, t, additive);
        }
        else __skelplayer_machine_play(ch, l.current, 1, additive);
        if (mc.data.inertial) {
            t = l.before;
            l.before = l.last;
            l.last = t;
            l.last_dt = dt;
        }
        l.last ??= __skelplayer_frame();
        __skelplayer_frame_copy(mc.sum, l.last);
        __skelplayer_mix_write(ch, mc, w, l.data.mask);
    }
}

// ---- inertialization ------------------------------------------------------------------------------
// Only the new state plays, and the gap to the pose that was shown fades out on a curve that keeps its speed.

/// The lists of a frame that fade, in a fixed order: [list, whether it holds bone values].
function __skelplayer_inertia_lists(frame) {
    var out = [frame.loc, frame.col, frame.dark, frame.ik], i;
    for (i = 0; i < array_length(frame.con); i++) array_push(out, frame.con[i]);
    for (i = 0; i < array_length(frame.deform); i++) array_push(out, frame.deform[i]);
    return out;
}

function __skelplayer_inertia(target, last, before, dt, duration) {
    var t = __skelplayer_inertia_lists(target), p = last == undefined ? undefined : __skelplayer_inertia_lists(last), q = before == undefined || dt <= 0 ? undefined : __skelplayer_inertia_lists(before), out = [], i, j, n, row;
    for (i = 0; i < array_length(t); i++) {
        row = [];
        var a = t[i], b = p == undefined ? undefined : p[i], c = q == undefined ? undefined : q[i];
        n = array_length(a ?? (b ?? []));
        for (j = 0; j < n; j++) {
            if (i == 3 && j mod 5 > 1) {   // the switches of an IK constraint don't fade
                array_push(row, undefined);
                continue;
            }
            var xx = 0, v = 0, side = 1, turn = i == 0 && j mod 7 == 2;
            if (p != undefined) {
                var pv = b == undefined ? 0 : b[j];
                xx = pv - (a == undefined ? 0 : a[j]);
                if (turn) xx -= 360 * floor(xx / 360 + 0.5);
                if (q != undefined) {
                    v = pv - (c == undefined ? 0 : c[j]);
                    if (turn) v -= 360 * floor(v / 360 + 0.5);
                    v /= dt;
                }
            }
            if (xx < 0) {
                xx = -xx;
                v = -v;
                side = -1;
            }
            v = min(v, 0);
            var s = v * 1000000000 < 0 ? min(duration, -5 * xx / v) : duration;
            if (s * 1000000000 <= 0 || (xx * 1000000000 <= 0 && v * 1000000000 >= 0)) {
                array_push(row, undefined);
                continue;
            }
            var g = (-8 * v * s - 20 * xx) / (s * s);
            array_push(row, [xx, v, g / 2, -(3 * g * s * s + 12 * v * s + 20 * xx) / (2 * power(s, 3)), (3 * g * s * s + 16 * v * s + 30 * xx) / (2 * power(s, 4)), -(g * s * s + 6 * v * s + 12 * xx) / (2 * power(s, 5)), s, side]);
        }
        array_push(out, row);
    }
    return out;
}

function __skelplayer_inertia_add(inertia, frame, t) {
    var i, j, k, lists, first = 4 + array_length(frame.con);
    for (i = first; i < array_length(inertia); i++) if (array_length(inertia[i]) && frame.deform[i - first] == undefined) {
        frame.deform[i - first] = array_create(array_length(inertia[i]), 0);
        frame.deform_used = true;
    }
    lists = __skelplayer_inertia_lists(frame);
    for (i = 0; i < array_length(inertia); i++) for (j = 0; j < array_length(inertia[i]); j++) {
        k = inertia[i][j];
        if (k == undefined || t >= k[6]) continue;
        lists[i][j] += k[7] * (((((k[5] * t + k[4]) * t + k[3]) * t + k[2]) * t + k[1]) * t + k[0]);
    }
}
