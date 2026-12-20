// GMSkelPlayer: posing. Animations write into flat arrays, then bones and constraints are worked out.
//
// Everything here is in the skeleton's own space: Y up, degrees counter-clockwise.
//   loc, app  7 numbers for each bone: x, y, rotation, scale x, scale y, shear x, shear y (animated / after constraints)
//   wm        6 numbers for each bone: a, b, c, d, x, y. A point (px, py) of the bone is at (a*px + c*py + x, b*px + d*py + y)

/// Back to the setup pose.
function __skelplayer_pose_reset(ch) {
    var sk = ch.skeleton, n = sk.bone_count, s = sk.slot_count, i;
    array_copy(ch.loc, 0, sk.bone_setup, 0, n * 7);
    array_copy(ch.inh, 0, sk.bone_inherit, 0, n);
    array_copy(ch.att, 0, sk.slot_att, 0, s);
    array_copy(ch.col, 0, sk.slot_colour, 0, s * 4);
    array_copy(ch.dark, 0, sk.slot_dark, 0, s * 3);
    ch.order = sk.order;
    if (ch.seq_used) {
        for (i = 0; i < s; i++) ch.seq[i] = -1;
        ch.seq_used = false;
    }
    if (ch.deform_used) {
        for (i = 0; i < sk.deform_count; i++) ch.deform[i] = undefined;
        ch.deform_used = false;
    }
    if (array_length(sk.ik)) array_copy(ch.ik, 0, sk.ik_setup, 0, array_length(sk.ik) * 5);
    for (i = 0; i < array_length(sk.con); i++) array_copy(ch.con[i], 0, sk.con_setup[i], 0, array_length(sk.con_setup[i]));
}

/// Applies an animation at `time`, mixed with `alpha` over what is there. `add` adds the change from the setup pose instead.
function __skelplayer_apply(ch, anim, time, alpha, add, loc) {
    var sk = ch.skeleton, lines = anim.lines, count = array_length(lines), hold = (alpha - 0.5) * __SKP_EXACT >= 0, full = alpha >= 1;
    var setup = sk.bone_setup, li, tl, kind, times, n, k, lo, hi, mid, u, at, j, v, v1, c, e, vals, curves, o, t0, t1, f, arr, base, i;
    for (li = 0; li < count; li++) {
        tl = lines[li];
        kind = tl[0];
        times = tl[2];
        // The last key at or before `time`, or -1.
        hi = tl[5];
        if ((time - times[0]) * __SKP_EXACT < 0) k = -1;
        else if (hi < 2 || (time - times[hi - 1]) * __SKP_EXACT >= 0) k = hi - 1;
        else {
            lo = 0;
            while (hi - lo > 1) {
                mid = (lo + hi) div 2;
                if ((times[mid] - time) * __SKP_EXACT <= 0) lo = mid; else hi = mid;
            }
            k = lo;
        }
        if (kind < 4) {
            // Numbers: bone values (added to or multiplied with the setup) and colours (as they are).
            o = tl[1];
            n = tl[6];
            vals = tl[3];
            if (kind < 2) { arr = loc; base = setup; }
            else if (kind == 2) { arr = ch.col; base = sk.slot_colour; }
            else { arr = ch.dark; base = sk.slot_dark; }
            at = k * n;
            f = 0;
            if (k >= 0 && k + 1 < tl[5]) {
                t0 = times[k];
                t1 = times[k + 1];
                f = t1 > t0 ? (time - t0) / (t1 - t0) : 1;
                curves = tl[4];
            }
            for (j = 0; j < n; j++) {
                if (k < 0) v = kind == 1 ? 1 : (kind == 0 ? 0 : base[o + j]);
                else {
                    v = vals[at + j];
                    if (f > 0) {
                        v1 = vals[at + n + j];
                        c = curves[at + j];
                        if (is_array(c)) {
                            if (array_length(c) == 4) e = __skelplayer_bezier(c[0], c[1], c[2], c[3], f);
                            else {
                                u = f * __SKP_STEPS;
                                i = floor(u);
                                e = c[i];
                                e += (c[i + 1] - e) * (u - i);
                            }
                            v += (v1 - v) * e;
                        }
                        else if (c == 0) v += (v1 - v) * f;
                    }
                }
                i = o + j;
                if (add && kind < 2) {
                    arr[i] += kind == 0 ? v * alpha : base[i] * (v - 1) * alpha;
                    continue;
                }
                if (kind == 0) v += base[i];
                else if (kind == 1) v *= base[i];
                if (full) arr[i] = v; else arr[i] += (v - arr[i]) * alpha;
            }
            continue;
        }
        switch (kind) {
            case __SKP_T_ATTACH:
                if (hold) ch.att[tl[1]] = k < 0 ? sk.slot_att[tl[1]] : tl[3][k];
                break;
            case __SKP_T_INHERIT:
                if (hold) ch.inh[tl[1]] = k < 0 ? sk.bone_inherit[tl[1]] : tl[3][k];
                break;
            case __SKP_T_ORDER:
                if (hold) ch.order = k < 0 ? sk.order : tl[3][k];
                break;
            case __SKP_T_SEQUENCE:
                if (hold && k >= 0 && ch.att[tl[1]] == tl[7]) __skelplayer_apply_sequence(ch, tl, k, time);
                break;
            case __SKP_T_DEFORM:
                __skelplayer_apply_deform(ch, tl, k, time, alpha, add);
                break;
            case __SKP_T_IK:
                o = tl[1] * 5;
                arr = ch.ik;
                base = sk.ik_setup;
                vals = tl[3];
                f = 0;
                if (k >= 0 && k + 1 < tl[5] && times[k + 1] > times[k]) f = (time - times[k]) / (times[k + 1] - times[k]);
                for (j = 0; j < 2; j++) {
                    if (k < 0) v = base[o + j];
                    else {
                        v = vals[k * 2 + j];
                        if (f > 0) v += (vals[k * 2 + 2 + j] - v) * f;
                    }
                    arr[o + j] += (v - arr[o + j]) * alpha;
                }
                if (hold) for (j = 0; j < 3; j++) arr[o + 2 + j] = k < 0 ? base[o + 2 + j] : tl[7][k * 3 + j];
                break;
            case __SKP_T_CON:
                __skelplayer_apply_con(ch.con[tl[1]], sk.con_setup[tl[1]], tl, k, time, alpha);
                break;
        }
    }
}

/// How far a curve has come at `f` (0..1).
function __skelplayer_ease(c, f) {
    if (!is_array(c)) return c == 0 ? f : 0;
    if (array_length(c) == 4) return __skelplayer_bezier(c[0], c[1], c[2], c[3], f);
    var u = f * __SKP_STEPS, i = floor(u);
    return c[i] + (c[i + 1] - c[i]) * (u - i);
}

function __skelplayer_apply_con(state, setup, tl, k, time, alpha) {
    var n = tl[6], first = tl[7], vals = tl[3], times = tl[2], f = 0, v, j;
    if (k >= 0 && k + 1 < tl[5]) f = times[k + 1] > times[k] ? (time - times[k]) / (times[k + 1] - times[k]) : 1;
    for (j = 0; j < n; j++) {
        if (k < 0) v = setup[first + j];
        else {
            v = vals[k * n + j];
            if (f > 0) v += (vals[(k + 1) * n + j] - v) * __skelplayer_ease(tl[4][k * n + j], f);
        }
        state[first + j] += (v - state[first + j]) * alpha;
    }
}

function __skelplayer_apply_deform(ch, tl, k, time, alpha, add) {
    var aid = tl[7], n = tl[8], vals = tl[3], times = tl[2], j, e = 0, a, b, prev = ch.deform[aid], out;
    ch.deform_used = true;
    if (k >= 0 && k + 1 < tl[5]) e = __skelplayer_ease(tl[4][k], times[k + 1] > times[k] ? (time - times[k]) / (times[k + 1] - times[k]) : 1);
    if (!add && (prev == undefined || alpha >= 1)) {
        // Nothing to mix with: a key as it is, or a mix of two keys.
        if (k >= 0 && e == 0) {
            ch.deform[aid] = vals[k];
            return;
        }
        out = __skelplayer_deform_space(ch, aid, n);
        if (k < 0) for (j = 0; j < n; j++) out[j] = 0;
        else {
            a = vals[k];
            b = vals[k + 1];
            for (j = 0; j < n; j++) out[j] = a[j] + (b[j] - a[j]) * e;
        }
        ch.deform[aid] = out;
        return;
    }
    out = __skelplayer_deform_space(ch, aid, n);
    for (j = 0; j < n; j++) {
        var v = k < 0 ? 0 : vals[k][j], p = prev == undefined ? 0 : prev[j];
        if (e != 0) v += (vals[k + 1][j] - v) * e;
        out[j] = add ? p + v * alpha : p + (v - p) * alpha;
    }
    ch.deform[aid] = out;
}

/// The character's own list for one mesh, made when it is first needed.
function __skelplayer_deform_space(ch, aid, n) {
    var a = ch.deform_own[aid];
    if (!is_array(a) || array_length(a) != n) {
        a = array_create(n, 0);
        ch.deform_own[aid] = a;
    }
    return a;
}

function __skelplayer_apply_sequence(ch, tl, k, time) {
    var slot = tl[1], att = __skelplayer_shown(ch, slot);
    if (att == undefined || att.sequence == undefined) return;
    ch.seq[slot] = __skelplayer_sequence_frame(tl[3][k], time - tl[2][k], att.sequence.count);
    ch.seq_used = true;
}

/// Which picture of a sequence a key shows, `t` seconds after it. Key: [mode, index, delay].
function __skelplayer_sequence_frame(key, t, count) {
    var mode = key[0], f = key[1];
    if (mode == "hold" || count <= 1) return clamp(f, 0, count - 1);
    if (key[2] > 0) f += floor(t / key[2] + 0.000001);
    var back = string_pos("Reverse", mode) > 0;
    switch (back ? string_replace(mode, "Reverse", "") : mode) {
        case "once": f = min(f, count - 1); break;
        case "loop": f = f mod count; break;
        case "pingpong":
            var period = 2 * (count - 1);
            f = f mod period;
            if (f >= count) f = period - f;
            break;
    }
    return clamp(back ? count - 1 - f : f, 0, count - 1);
}

/// The attachment a slot shows now, looked up in the character's skins, or undefined.
function __skelplayer_shown(ch, slot) {
    var aid = ch.att[slot];
    if (aid < 0) return undefined;
    return ch.table[slot][aid];
}

// ---- bones --------------------------------------------------------------------------------------

/// Works out the world matrices of the bones in `list` (parents come before their children).
function __skelplayer_bones(app, wm, parent, inh, list) {
    var n = array_length(list), k, i, o, w, q, r, xx, yy, la, lb, lc, ld, pa, pb, pc, pd, sx, sy, s, c, mode, len, det, flip;
    for (k = 0; k < n; k++) {
        i = list[k];
        o = i * 7;
        w = i * 6;
        xx = app[o];
        yy = app[o + 1];
        r = app[o + 2];
        sx = app[o + 3];
        sy = app[o + 4];
        if (app[o + 5] == 0 && app[o + 6] == 0) {
            c = cos(r * __SKP_RAD);
            s = sin(r * __SKP_RAD);
            la = c * sx;
            lb = s * sx;
            lc = -s * sy;
            ld = c * sy;
        }
        else {
            la = cos((r + app[o + 5]) * __SKP_RAD) * sx;
            lb = sin((r + app[o + 5]) * __SKP_RAD) * sx;
            lc = -sin((r + app[o + 6]) * __SKP_RAD) * sy;
            ld = cos((r + app[o + 6]) * __SKP_RAD) * sy;
        }
        q = parent[i];
        if (q < 0) {
            wm[w] = la;
            wm[w + 1] = lb;
            wm[w + 2] = lc;
            wm[w + 3] = ld;
            wm[w + 4] = xx;
            wm[w + 5] = yy;
            continue;
        }
        q *= 6;
        pa = wm[q];
        pb = wm[q + 1];
        pc = wm[q + 2];
        pd = wm[q + 3];
        wm[w + 4] = pa * xx + pc * yy + wm[q + 4];
        wm[w + 5] = pb * xx + pd * yy + wm[q + 5];
        mode = inh[i];
        if (mode != 0) {
            len = sqrt(pa * pa + pb * pb);
            det = pa * pd - pb * pc;
            if (mode == 1) { pa = 1; pb = 0; pc = 0; pd = 1; }
            else if (mode == 2) { pa = len; pb = 0; pc = 0; pd = len * 1000000 > 1 ? abs(det) / len : 0; }
            else {
                flip = mode == 3 && det < 0 ? -1 : 1;
                if (len * 1000000 > 1) { pa /= len; pb /= len; } else { pa = 1; pb = 0; }
                pc = -pb * flip;
                pd = pa * flip;
            }
        }
        wm[w] = pa * la + pc * lb;
        wm[w + 1] = pb * la + pd * lb;
        wm[w + 2] = pa * lc + pc * ld;
        wm[w + 3] = pb * lc + pd * ld;
    }
}

function __skelplayer_branch(ch, bone) {
    var sk = ch.skeleton;
    __skelplayer_bones(ch.app, ch.wm, sk.bone_parent, ch.inh, sk.bone_below[bone]);
}

/// An angle between -180 and 180.
function __skelplayer_wrap(d) {
    d = d - 360 * floor((d + 180) / 360);
    return d <= -180 ? d + 360 : d;
}

/// The way round from one direction to another. Half a turn is always +180, so every machine turns the same way.
function __skelplayer_turn(d) {
    d = d - 360 * floor((d + 180) / 360);
    if ((d + 180) * 1000000000 < 1 || (180 - d) * 1000000000 < 1) return 180;
    return d;
}

/// Writes the local values that give bone `b` its world matrix.
function __skelplayer_local_from_world(ch, b) {
    var app = ch.app, wm = ch.wm, p = ch.skeleton.bone_parent[b], o = b * 7, w = b * 6;
    var a = wm[w], bb = wm[w + 1], c = wm[w + 2], d = wm[w + 3], xx = wm[w + 4], yy = wm[w + 5], det;
    if (p >= 0) {
        p *= 6;
        var pa = wm[p], pb = wm[p + 1], pc = wm[p + 2], pd = wm[p + 3], dx = xx - wm[p + 4], dy = yy - wm[p + 5];
        det = pa * pd - pb * pc;
        if (abs(det) * 1000000 * 1000000 >= 1) {
            xx = (pd * dx - pc * dy) / det;
            yy = (pa * dy - pb * dx) / det;
        }
        var mode = ch.inh[b];
        if (mode != 0) {
            var len = sqrt(pa * pa + pb * pb);
            if (mode == 1) { pa = 1; pb = 0; pc = 0; pd = 1; }
            else if (mode == 2) { pa = len; pb = 0; pc = 0; pd = len * 1000000 > 1 ? abs(det) / len : 0; }
            else {
                var flip = mode == 3 && det < 0 ? -1 : 1;
                if (len * 1000000 > 1) { pa /= len; pb /= len; } else { pa = 1; pb = 0; }
                pc = -pb * flip;
                pd = pa * flip;
            }
            det = pa * pd - pb * pc;
        }
        if (abs(det) * 1000000 * 1000000 >= 1) {
            var na = (pd * a - pc * bb) / det, nb = (pa * bb - pb * a) / det, nc = (pd * c - pc * d) / det;
            d = (pa * d - pb * c) / det;
            a = na;
            bb = nb;
            c = nc;
        }
    }
    app[o] = xx;
    app[o + 1] = yy;
    app[o + 5] = 0;
    var sx = sqrt(a * a + bb * bb), sy = sqrt(c * c + d * d);
    if (sx * 1000000 * 1000000 < 1) {
        app[o + 2] = 0;
        app[o + 3] = 0;
        app[o + 4] = 0;
        app[o + 6] = 0;
        return;
    }
    var r = (arctan2(bb, a) * __SKP_DEG);
    if (a * d - bb * c < 0) sy = -sy;
    app[o + 2] = r;
    app[o + 3] = sx;
    app[o + 4] = sy;
    app[o + 6] = sy == 0 ? 0 : __skelplayer_wrap((arctan2(d / sy, c / sy) * __SKP_DEG) - r - 90);
}

/// After the world matrices of some bones were changed: updates their local values and everything below them.
function __skelplayer_moved(ch, bones) {
    var sk = ch.skeleton, n = array_length(bones), i, j;
    if (n == 1) {
        __skelplayer_local_from_world(ch, bones[0]);
        if (array_length(sk.bone_children[bones[0]])) __skelplayer_bones(ch.app, ch.wm, sk.bone_parent, ch.inh, sk.bone_children[bones[0]]);
        return;
    }
    // In order, so a bone that was set keeps its matrix even when its parent was set too.
    var flag = ch.flag, parent = sk.bone_parent, one = ch.one, first = sk.bone_count;
    for (i = 0; i < n; i++) {
        flag[bones[i]] = 2;
        first = min(first, bones[i]);
    }
    for (i = first; i < sk.bone_count; i++) {
        if (flag[i] == 2) __skelplayer_local_from_world(ch, i);
        else {
            j = parent[i];
            if (j >= 0 && flag[j] != 0) {
                flag[i] = 1;
                one[0] = i;
                __skelplayer_bones(ch.app, ch.wm, parent, ch.inh, one);
            }
        }
    }
    for (i = first; i < sk.bone_count; i++) flag[i] = 0;
}

// ---- solving ------------------------------------------------------------------------------------

/// World matrices from the animated pose, then bones moved by code, then the constraints in their order.
function __skelplayer_solve(ch, delta) {
    var sk = ch.skeleton, steps = sk.steps, n = array_length(steps), i, st, c;
    array_copy(ch.app, 0, ch.loc, 0, sk.bone_count * 7);
    __skelplayer_bones(ch.app, ch.wm, sk.bone_parent, ch.inh, sk.bone_all);
    if (array_length(ch.moves)) __skelplayer_moves(ch);
    for (i = 0; i < n; i++) {
        st = steps[i];
        if (st.ik) {
            c = sk.ik[st.index];
            if (!c.skin || __skelplayer_find(ch.skin_cons, c.name) >= 0) __skelplayer_ik(ch, c, st.index * 5);
            continue;
        }
        c = sk.con[st.index];
        if (c.skin && __skelplayer_find(ch.skin_cons, c.name) < 0) continue;
        switch (c.type) {
            case __SKP_CON_TRANSFORM: __skelplayer_transform(ch, c, ch.con[st.index]); break;
            case __SKP_CON_PATH: __skelplayer_path(ch, c, ch.con[st.index]); break;
            case __SKP_CON_PHYSICS: __skelplayer_physics(ch, c, ch.con[st.index], delta); break;
            case __SKP_CON_SLIDER: __skelplayer_slider(ch, c, ch.con[st.index]); break;
        }
    }
    ch.room_ok = false;
}

/// Turns a bone by the angle between its tip and the target, as seen from (x, y).
function __skelplayer_ik_aim(ch, b, xx, yy, tipx, tipy, tx, ty, mix) {
    var p = ch.skeleton.bone_parent[b], d = __skelplayer_turn((arctan2(ty - yy, tx - xx) * __SKP_DEG) - (arctan2(tipy - yy, tipx - xx) * __SKP_DEG)), wm = ch.wm;
    if (p >= 0) {
        p *= 6;
        if (wm[p] * wm[p + 3] - wm[p + 1] * wm[p + 2] < 0) d = -d;
    }
    ch.app[b * 7 + 2] += d * mix;
}

function __skelplayer_ik(ch, c, s) {
    var mix = ch.ik[s], bones = c.bones, n = array_length(bones);
    if (mix * 100000 <= 0 || n == 0) return;
    var sk = ch.skeleton, wm = ch.wm, app = ch.app, w = c.target * 6, tx = wm[w + 4], ty = wm[w + 5];
    var p = bones[0], lens = sk.bone_length, f;
    w = p * 6;
    var px = wm[w + 4], py = wm[w + 5], pa = wm[w], pb = wm[w + 1], d = sqrt(sqr(tx - px) + sqr(ty - py));
    var compress = ch.ik[s + 3], stretch = ch.ik[s + 4];
    if (n == 1) {
        __skelplayer_ik_aim(ch, p, px, py, px + pa, py + pb, tx, ty, mix);
        var len = lens[p] * sqrt(pa * pa + pb * pb);
        if (len * 10000 > 1 && ((compress && d < len) || (stretch && d > len))) {
            f = (d / len - 1) * mix + 1;
            app[p * 7 + 3] *= f;
            if (c.uniform) app[p * 7 + 4] *= f;
        }
        __skelplayer_branch(ch, p);
        return;
    }
    var h = bones[1], q = h * 6, cx = wm[q + 4], cy = wm[q + 5], tipx = wm[q] * lens[h] + cx, tipy = wm[q + 1] * lens[h] + cy;
    var a = sqrt(sqr(cx - px) + sqr(cy - py)), b = sqrt(sqr(tipx - cx) + sqr(tipy - cy));
    if (a * 10000 < 1 || b * 10000 < 1) {
        if (cx != px || cy != py) __skelplayer_ik_aim(ch, p, px, py, cx, cy, tx, ty, mix);
        else __skelplayer_ik_aim(ch, p, px, py, px + pa, py + pb, tx, ty, mix);
        __skelplayer_branch(ch, p);
        return;
    }
    if (stretch && d > a + b) {
        // Out of reach: straighten towards the target first, then make the first bone longer.
        __skelplayer_ik_aim(ch, p, px, py, cx, cy, tx, ty, mix);
        __skelplayer_branch(ch, p);
        __skelplayer_ik_end(ch, h, tx, ty, mix);
        f = (d / (a + b) - 1) * mix + 1;
        app[p * 7 + 3] *= f;
        if (c.uniform) app[p * 7 + 4] *= f;
        __skelplayer_branch(ch, p);
        return;
    }
    var soft = ch.ik[s + 1];
    if (soft > 0 && d > a + b - soft) d = a + b - soft * exp(-(d - (a + b - soft)) / soft);
    d = min(max(d, abs(a - b) + 0.000001), a + b - 0.000001);
    var turn = __skelplayer_arccos(clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1));
    if (!ch.ik[s + 2]) turn = -turn;
    if (pa * wm[w + 3] - pb * wm[w + 2] < 0) turn = -turn;   // a mirrored chain bends the other way
    var delta = __skelplayer_turn((arctan2(ty - py, tx - px) * __SKP_DEG) - turn - (arctan2(cy - py, cx - px) * __SKP_DEG)), pp = sk.bone_parent[p];
    if (pp >= 0) {
        pp *= 6;
        if (wm[pp] * wm[pp + 3] - wm[pp + 1] * wm[pp + 2] < 0) delta = -delta;
    }
    app[p * 7 + 2] += delta * mix;
    __skelplayer_branch(ch, p);
    __skelplayer_ik_end(ch, h, tx, ty, mix);
}

/// Points the second bone of a chain at the target.
function __skelplayer_ik_end(ch, h, tx, ty, mix) {
    var wm = ch.wm, q = h * 6, len = max(ch.skeleton.bone_length[h], 0.001), xx = wm[q + 4], yy = wm[q + 5];
    __skelplayer_ik_aim(ch, h, xx, yy, wm[q] * len + xx, wm[q + 1] * len + yy, tx, ty, mix);
    __skelplayer_branch(ch, h);
}

/// One property of a world matrix: 0 rotation, 1 x, 2 y, 3 scale x, 4 scale y, 5 shear.
function __skelplayer_world_prop(wm, w, prop) {
    switch (prop) {
        case 0: return (arctan2(wm[w + 1], wm[w]) * __SKP_DEG);
        case 1: return wm[w + 4];
        case 2: return wm[w + 5];
        case 3: return sqrt(sqr(wm[w]) + sqr(wm[w + 1]));
        case 4: return sqrt(sqr(wm[w + 2]) + sqr(wm[w + 3]));
    }
    return __skelplayer_wrap((arctan2(wm[w + 3], wm[w + 2]) * __SKP_DEG) - (arctan2(wm[w + 1], wm[w]) * __SKP_DEG) - 90);
}

/// The same from local values.
function __skelplayer_local_prop(app, o, prop) {
    static place = [2, 0, 1, 3, 4, 6];
    return app[o + place[prop]];
}

/// Turns the axes of a world matrix.
function __skelplayer_rotate(wm, w, deg) {
    if (deg == 0) return;
    var c = cos(deg * __SKP_RAD), s = sin(deg * __SKP_RAD), a = wm[w], b = wm[w + 1];
    wm[w] = c * a - s * b;
    wm[w + 1] = s * a + c * b;
    a = wm[w + 2];
    b = wm[w + 3];
    wm[w + 2] = c * a - s * b;
    wm[w + 3] = s * a + c * b;
}

function __skelplayer_transform(ch, c, mix) {
    static place = [2, 0, 1, 3, 4, 6];
    if (mix[0] == 0 && mix[1] == 0 && mix[2] == 0 && mix[3] == 0 && mix[4] == 0 && mix[5] == 0) return;
    var wm = ch.wm, app = ch.app, s = c.source * 6, off = c.offsets, props = c.props, i, j, p, v, xx, yy, m, o, w;
    var val = [0, 0, 0, 0, 0, 0], has = [false, false, false, false, false, false];
    var mirrored = !c.local_source && wm[s] * wm[s + 3] - wm[s + 1] * wm[s + 2] < 0;
    xx = wm[s] * off[1] + wm[s + 2] * off[2] + wm[s + 4];
    yy = wm[s + 1] * off[1] + wm[s + 3] * off[2] + wm[s + 5];
    for (i = 0; i < array_length(props); i++) {
        p = props[i];   // [from, offset, to, offset, max, scale]
        if (c.local_source) v = __skelplayer_local_prop(app, c.source * 7, p[0]);
        else v = p[0] == 1 ? xx : (p[0] == 2 ? yy : __skelplayer_world_prop(wm, s, p[0]));
        j = p[2];
        v = (v - p[1]) * p[5] + p[3];
        if (c.clamped) v = min(max(v, min(p[3], p[4])), max(p[3], p[4]));
        if (c.local_source || !((j == 1 || j == 2) && (p[0] == 1 || p[0] == 2))) v += (mirrored && (j == 0 || j == 5)) ? -off[j] : off[j];
        val[j] += v;
        has[j] = true;
    }
    if (c.local_target) {
        for (i = 0; i < array_length(c.bones); i++) {
            o = c.bones[i] * 7;
            for (j = 0; j < 6; j++) {
                m = has[j] ? mix[j] : 0;
                if (m == 0) continue;
                p = o + place[j];
                if (c.additive) {
                    if (j == 3 || j == 4) app[p] *= (val[j] - 1) * m + 1; else app[p] += val[j] * m;
                }
                else if (j == 0 || j == 5) app[p] += __skelplayer_wrap(val[j] - app[p]) * m;
                else app[p] += (val[j] - app[p]) * m;
            }
        }
        for (i = 0; i < array_length(c.bones); i++) __skelplayer_branch(ch, c.bones[i]);
        return;
    }
    for (i = 0; i < array_length(c.bones); i++) {
        w = c.bones[i] * 6;
        if (has[0] && mix[0] != 0) __skelplayer_rotate(wm, w, (c.additive ? val[0] : __skelplayer_wrap(val[0] - (arctan2(wm[w + 1], wm[w]) * __SKP_DEG))) * mix[0]);
        if (has[1] && mix[1] != 0) wm[w + 4] += (c.additive ? val[1] : val[1] - wm[w + 4]) * mix[1];
        if (has[2] && mix[2] != 0) wm[w + 5] += (c.additive ? val[2] : val[2] - wm[w + 5]) * mix[2];
        for (j = 3; j < 5; j++) if (has[j] && mix[j] != 0) {
            p = w + (j - 3) * 2;
            v = sqrt(sqr(wm[p]) + sqr(wm[p + 1]));
            if (v * 100000 < 1) continue;
            m = c.additive ? (val[j] - 1) * mix[j] + 1 : (v + (val[j] - v) * mix[j]) / v;
            wm[p] *= m;
            wm[p + 1] *= m;
        }
        if (has[5] && mix[5] != 0) {
            xx = (arctan2(wm[w + 1], wm[w]) * __SKP_DEG);
            yy = __skelplayer_wrap((arctan2(wm[w + 3], wm[w + 2]) * __SKP_DEG) - xx);
            yy += xx + (c.additive ? val[5] : __skelplayer_wrap(90 + val[5] - yy)) * mix[5];
            v = sqrt(sqr(wm[w + 2]) + sqr(wm[w + 3]));
            wm[w + 2] = cos(yy * __SKP_RAD) * v;
            wm[w + 3] = sin(yy * __SKP_RAD) * v;
        }
    }
    __skelplayer_moved(ch, c.bones);
}

function __skelplayer_slider(ch, c, state) {
    if (state[1] * 100000 <= 0) return;
    var sk = ch.skeleton, anim = sk.anims[c.animation], time = state[0], d = anim.duration;
    if (c.bone >= 0) time = (c.local ? __skelplayer_local_prop(ch.app, c.bone * 7, c.prop) : __skelplayer_world_prop(ch.wm, c.bone * 6, c.prop)) * c.scale + c.offset;
    if (d > 0) time = c.loop ? __skelplayer_loop_time(time, d) : clamp(time, 0, d);
    __skelplayer_apply(ch, anim, time, min(1, state[1]), c.additive, ch.app);
    __skelplayer_bones(ch.app, ch.wm, sk.bone_parent, ch.inh, sk.bone_all);
}

/// Bones that swing. The start and the tip of the bone each follow the animation on a damped spring.
function __skelplayer_physics(ch, c, state, delta) {
    var wm = ch.wm, w = c.bone * 6, mix = state[6], sim = ch.sims[c.sim], a = wm[w], b = wm[w + 1], axis = sqrt(a * a + b * b), k;
    if (axis == 0) axis = 1;
    var len = max(10, ch.skeleton.bone_length[c.bone] * axis), xx = wm[w + 4], yy = wm[w + 5], tx = xx + a / axis * len, ty = yy + b / axis * len;
    // sim: ready, time left over, offset x y and speed x y of the start, the same of the tip, last start x y, last tip x y
    if (sim[0] == 0) {
        for (k = 1; k < 10; k++) sim[k] = 0;
        sim[0] = 1;
        sim[10] = xx;
        sim[11] = yy;
        sim[12] = tx;
        sim[13] = ty;
    }
    if (delta > 0) {
        var step = 1 / c.fps, steps;
        sim[1] += delta;
        steps = floor(sim[1] / step);
        sim[1] -= steps * step;
        steps = min(steps, c.fps);   // at most one second of catching up
        if (steps > 0) {
            var ox = sim[2] - (xx - sim[10]) * state[0], oy = sim[3] - (yy - sim[11]) * state[0], ex = sim[6] - (tx - sim[12]) * state[0], ey = sim[7] - (ty - sim[13]) * state[0];
            var ovx = sim[4], ovy = sim[5], evx = sim[8], evy = sim[9], fast, pull = state[1], limit = c.limit;
            var inv = (state[3] > 0 ? 1 / state[3] : 1) * step, keep = power(clamp(state[2], 0, 1), 60 * step), fx = state[4] * 100, fy = -state[5] * 100;
            repeat (steps) {
                ovx = (ovx + (fx - pull * ox) * inv) * keep;
                ovy = (ovy + (fy - pull * oy) * inv) * keep;
                fast = sqrt(ovx * ovx + ovy * ovy);
                if (fast > limit) { ovx *= limit / fast; ovy *= limit / fast; }
                ox += ovx * step;
                oy += ovy * step;
                evx = (evx + (fx - pull * ex) * inv) * keep;
                evy = (evy + (fy - pull * ey) * inv) * keep;
                fast = sqrt(evx * evx + evy * evy);
                if (fast > limit) { evx *= limit / fast; evy *= limit / fast; }
                ex += evx * step;
                ey += evy * step;
            }
            sim[2] = ox;
            sim[3] = oy;
            sim[4] = ovx;
            sim[5] = ovy;
            sim[6] = ex;
            sim[7] = ey;
            sim[8] = evx;
            sim[9] = evy;
            sim[10] = xx;
            sim[11] = yy;
            sim[12] = tx;
            sim[13] = ty;
        }
    }
    if (mix == 0) return;
    wm[w + 4] += sim[2] * c.px * mix;
    wm[w + 5] += sim[3] * c.py * mix;
    if (c.turn != 0 || c.scale != 0 || c.shear != 0) {
        var fromx = tx - xx, fromy = ty - yy, tox = fromx + sim[6], toy = fromy + sim[7];
        var angle = __skelplayer_wrap((arctan2(toy, tox) * __SKP_DEG) - (arctan2(fromy, fromx) * __SKP_DEG));
        __skelplayer_rotate(wm, w, angle * c.turn * mix);
        if (c.shear != 0) {
            var r = angle * c.shear * mix;
            a = wm[w];
            b = wm[w + 1];
            wm[w] = a * cos(r * __SKP_RAD) - b * sin(r * __SKP_RAD);
            wm[w + 1] = a * sin(r * __SKP_RAD) + b * cos(r * __SKP_RAD);
        }
        if (c.scale != 0) {
            var f = (sqrt(tox * tox + toy * toy) / len - 1) * c.scale * mix + 1;
            wm[w] *= f;
            wm[w + 1] *= f;
            if (c.volume) {
                var v = abs(f), g = c.volume == 1 ? f : (v >= 0.7 ? 1 / v : 4 - 3.67347 * v);
                wm[w + 2] *= g;
                wm[w + 3] *= g;
            }
        }
    }
    __skelplayer_moved(ch, c.bones);
}

// ---- paths --------------------------------------------------------------------------------------

function __skelplayer_cubic(p0, p1, p2, p3, s) {
    var u = 1 - s;
    return u * u * u * p0 + 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s * p3;
}

/// A path from its points in the world (in-handle, point, out-handle for each), ready to be measured, or undefined.
function __skelplayer_path_build(v, att) {
    var points = array_length(v) div 6, closed = att.closed, i, s, o, nx, xx, yy, px, py, u, sum = 0;
    if (points < 2 && !(closed && points >= 1)) return undefined;
    var n = closed ? points : points - 1, curves = [], tables = [], ends = [];
    var even = att.constant_speed || array_length(att.lengths) == 0;
    for (i = 0; i < n; i++) {
        o = 6 * i;
        nx = closed && i == points - 1 ? 0 : o + 6;
        var cv = [v[o + 2], v[o + 3], v[o + 4], v[o + 5], v[nx], v[nx + 1], v[nx + 2], v[nx + 3]], t = [0];
        array_push(curves, cv);
        px = cv[0];
        py = cv[1];
        for (s = 1; s <= 16; s++) {
            u = s / 16;
            xx = __skelplayer_cubic(cv[0], cv[2], cv[4], cv[6], u);
            yy = __skelplayer_cubic(cv[1], cv[3], cv[5], cv[7], u);
            array_push(t, t[s - 1] + sqrt(sqr(xx - px) + sqr(yy - py)));
            px = xx;
            py = yy;
        }
        array_push(tables, t);
        if (even) sum += t[16]; else if (i < array_length(att.lengths)) sum = att.lengths[i];
        array_push(ends, sum);
    }
    if (sum * 100000 < 1) return undefined;
    return { curves: curves, tables: tables, ends: ends, total: sum, even: even, closed: closed };
}

/// The point at a distance along a path: pushes x, y and direction onto `out`.
function __skelplayer_path_at(path, dist, out) {
    var total = path.total, curves = path.curves, n = array_length(curves), cv, ang, i = 0, u;
    if (path.closed) dist -= total * floor(dist / total);
    else if (dist < 0) {
        cv = curves[0];
        ang = (arctan2(cv[3] - cv[1], cv[2] - cv[0]) * __SKP_DEG);
        array_push(out, cv[0] + cos(ang * __SKP_RAD) * dist, cv[1] + sin(ang * __SKP_RAD) * dist, ang);
        return;
    }
    else if (dist > total) {
        cv = curves[n - 1];
        ang = (arctan2(cv[7] - cv[5], cv[6] - cv[4]) * __SKP_DEG);
        array_push(out, cv[6] + cos(ang * __SKP_RAD) * (dist - total), cv[7] + sin(ang * __SKP_RAD) * (dist - total), ang);
        return;
    }
    var ends = path.ends;
    while (i < n - 1 && dist > ends[i]) i++;
    var start = i > 0 ? ends[i - 1] : 0, span = ends[i] - start;
    u = span * 100000 > 1 ? (dist - start) / span : 0;
    if (path.even) {
        var t = path.tables[i], want = u * t[16], s = 1;
        while (s < 16 && t[s] < want) s++;
        var seg = t[s] - t[s - 1];
        u = (s - 1 + (seg * 100000 > 1 ? (want - t[s - 1]) / seg : 0)) / 16;
    }
    cv = curves[i];
    var r = 1 - u;
    var dx = 3 * r * r * (cv[2] - cv[0]) + 6 * r * u * (cv[4] - cv[2]) + 3 * u * u * (cv[6] - cv[4]);
    var dy = 3 * r * r * (cv[3] - cv[1]) + 6 * r * u * (cv[5] - cv[3]) + 3 * u * u * (cv[7] - cv[5]);
    if (sqrt(dx * dx + dy * dy) * 100000 < 1) {
        dx = cv[6] - cv[0];
        dy = cv[7] - cv[1];
    }
    array_push(out, __skelplayer_cubic(cv[0], cv[2], cv[4], cv[6], u), __skelplayer_cubic(cv[1], cv[3], cv[5], cv[7], u), (arctan2(dy, dx) * __SKP_DEG));
}

function __skelplayer_path(ch, c, state) {
    var mr = state[2], mx = state[3], my = state[4];
    if (mr == 0 && mx == 0 && my == 0) return;
    var att = __skelplayer_shown(ch, c.slot);
    if (att == undefined || att.kind != __SKP_PATH) return;
    var verts = [];
    __skelplayer_vertices(ch, c.slot, att, verts, ch.wm);
    var path = __skelplayer_path_build(verts, att);
    if (path == undefined) return;
    var sk = ch.skeleton, wm = ch.wm, n = array_length(c.bones), i, w, tangents = c.rotate == 0, count = tangents ? n : n + 1, lengths = [], spaces = [0], len, sum = 0;
    for (i = 0; i < n; i++) {
        w = c.bones[i] * 6;
        array_push(lengths, sk.bone_length[c.bones[i]] * sqrt(sqr(wm[w]) + sqr(wm[w + 1])));
    }
    for (i = 0; i < count - 1; i++) {
        len = lengths[i];
        if (c.spacing == 0) len = len * 100000 < 1 ? 0 : len + state[1];
        else if (c.spacing < 3) len = state[1];
        sum += len;
        array_push(spaces, len);
    }
    if (c.spacing == 3 && sum * 100000 > 1) for (i = 1; i < count; i++) spaces[i] *= path.total * (1 - min(1, state[1])) / sum;
    var p = c.percent ? state[0] * path.total : state[0], points = [];
    for (i = 0; i < count; i++) {
        p += c.spacing == 1 ? spaces[i] * path.total : spaces[i];
        __skelplayer_path_at(path, p, points);
    }
    for (i = 0; i < n; i++) {
        w = c.bones[i] * 6;
        wm[w + 4] += (points[i * 3] - wm[w + 4]) * mx;
        wm[w + 5] += (points[i * 3 + 1] - wm[w + 5]) * my;
        if (mr <= 0) continue;
        var r = points[i * 3 + 2];
        if (!tangents) {
            var dx = points[i * 3 + 3] - wm[w + 4], dy = points[i * 3 + 4] - wm[w + 5], dist = sqrt(dx * dx + dy * dy);
            if (c.rotate == 2 && lengths[i] * 100000 >= 1) {
                var s = (dist / lengths[i] - 1) * mr + 1;
                wm[w] *= s;
                wm[w + 1] *= s;
            }
            if (dist * 100000 > 1) r = (arctan2(dy, dx) * __SKP_DEG);
        }
        var side = wm[w] * wm[w + 3] - wm[w + 1] * wm[w + 2] < 0 ? -1 : 1;
        __skelplayer_rotate(wm, w, __skelplayer_wrap(r - (arctan2(wm[w + 1], wm[w]) * __SKP_DEG) + c.offset * side) * mr);
    }
    __skelplayer_moved(ch, c.bones);
}

// ---- vertices -----------------------------------------------------------------------------------

/// Vertices of a mesh, box, path or mask, through the matrices in `m` (the character's wm or rm). Writes x, y pairs into `out`.
function __skelplayer_vertices(ch, slot, att, out, m) {
    var v = att.verts, n = att.count, d = ch.deform_used && att.deform >= 0 ? ch.deform[att.deform] : undefined, i, k = 0, p = 0, w, xx, yy, bx, by, t, c;
    if (!att.weighted) {
        w = ch.skeleton.slot_bone[slot] * 6;
        var a = m[w], b = m[w + 1], cc = m[w + 2], dd = m[w + 3], ox = m[w + 4], oy = m[w + 5];
        n *= 2;
        if (d == undefined) {
            for (i = 0; i < n; i += 2) {
                bx = v[i];
                by = v[i + 1];
                out[i] = a * bx + cc * by + ox;
                out[i + 1] = b * bx + dd * by + oy;
            }
            return;
        }
        for (i = 0; i < n; i += 2) {
            bx = v[i] + d[i];
            by = v[i + 1] + d[i + 1];
            out[i] = a * bx + cc * by + ox;
            out[i + 1] = b * bx + dd * by + oy;
        }
        return;
    }
    for (i = 0; i < n; i++) {
        c = v[p];
        p++;
        xx = 0;
        yy = 0;
        repeat (c) {
            w = v[p] * 6;
            bx = v[p + 1];
            by = v[p + 2];
            t = v[p + 3];
            if (d != undefined) {
                bx += d[k];
                by += d[k + 1];
                k += 2;
            }
            xx += (m[w] * bx + m[w + 2] * by + m[w + 4]) * t;
            yy += (m[w + 1] * bx + m[w + 3] * by + m[w + 5]) * t;
            p += 4;
        }
        out[i * 2] = xx;
        out[i * 2 + 1] = yy;
    }
}
