// GMSkelPlayer: drawing. Characters are written into one vertex buffer, which is sent when the picture page or the blend mode changes.

/// Draws one character at its place in the room.
function skelplayer_draw(ch) {
    var b = __skelplayer_batch();
    if (b.open) {
        skelplayer_batch_add(ch);
        return;
    }
    skelplayer_batch_begin();
    skelplayer_batch_add(ch);
    skelplayer_batch_end();
}

/// Starts a batch: characters added until skelplayer_batch_end go out together, in as few draw calls as their pictures allow.
/// If a shader is set, it is used: it gets ordinary sprite vertices. Without one, the player's own shader draws all blend modes and two-colour tints.
function skelplayer_batch_begin() {
    var b = __skelplayer_batch();
    if (b.open) return;
    b.open = true;
    b.sent = 0;
    b.own = shader_current() == -1;
    b.blend = gpu_get_blendmode_ext();
    b.filter = gpu_get_texfilter();
    b.now_filter = b.filter;
    b.texture = undefined;
    b.mode = -1;
    if (b.own) {
        shader_set(shd_skelplayer);
        shader_set_uniform_f(b.u_tint, 1, 1, 1, 1);
        gpu_set_blendmode_ext(bm_one, bm_inv_src_alpha);
    }
}

/// Adds a character to the batch.
function skelplayer_batch_add(ch) {
    if (!__skelplayer_is_ch(ch)) return;
    var b = __skelplayer_batch();
    if (!b.open) {
        skelplayer_draw(ch);
        return;
    }
    var sk = ch.skeleton;
    if (!sk.textures_done && !__skelplayer_textures(sk)) return;
    __skelplayer_emit(b, ch, __skelplayer_room(ch));
}

/// Sends what is left and puts the drawing settings back. Returns the number of draw calls the batch took.
function skelplayer_batch_end() {
    var b = __skelplayer_batch();
    if (!b.open) return 0;
    __skelplayer_send(b);
    if (b.own) shader_reset();
    gpu_set_blendmode_ext(b.blend);
    if (b.now_filter != b.filter) gpu_set_texfilter(b.filter);
    b.open = false;
    b.texture = undefined;
    return b.sent;
}

/// Draws the bones, hit areas and masks of a character, to see what it is made of.
function skelplayer_draw_debug(ch, colour = c_lime) {
    if (!__skelplayer_is_ch(ch)) return;
    var m = __skelplayer_room(ch), sk = ch.skeleton, i, k, w, p, n, was = draw_get_colour(), a = draw_get_alpha();
    draw_set_alpha(1);
    for (i = 0; i < sk.slot_count; i++) {
        p = skelplayer_get_shape(ch, sk.slot_names[i]);
        if (p == undefined) continue;
        n = array_length(p);
        draw_set_colour(__skelplayer_shown(ch, i).kind == __SKP_BOX ? c_yellow : c_fuchsia);
        for (k = 0; k < n; k += 2) draw_line_width(p[k], p[k + 1], p[(k + 2) mod n], p[(k + 3) mod n], 2);
    }
    draw_set_colour(colour);
    for (i = 0; i < sk.bone_count; i++) {
        w = i * 6;
        n = sk.bone_length[i];
        if (n > 0) draw_line_width(m[w + 4], m[w + 5], m[w + 4] + m[w] * n, m[w + 5] + m[w + 1] * n, 2);
        draw_circle(m[w + 4], m[w + 5], 3, false);
    }
    draw_set_colour(was);
    draw_set_alpha(a);
}

// ---- recorded clips -------------------------------------------------------------------------------

/// Records an animation as ready-made frames, for crowds: drawing a recorded character costs almost nothing, however many bones it has.
/// A recorded clip has no events, no mixing and no moving of bones. Returns the clip, or undefined. Free it with skelplayer_clip_free.
/// With `own_shader` true the clip is for a shader of the game, which must then be set when it is drawn.
function skelplayer_clip_create(skeleton, animation, skin = undefined, fps = 30, own_shader = false) {
    if (!skelplayer_is_ready(skeleton)) {
        __skelplayer_no(undefined, "the pictures of the skeleton are not loaded yet");
        return undefined;
    }
    var d = skelplayer_get_duration(skeleton, animation);
    if (d < 0) {
        __skelplayer_no(undefined, "there is no animation '" + string(animation) + "'");
        return undefined;
    }
    var n = clamp(round(d * fps), 1, 2000), ch = skelplayer_create(skeleton, 0, 0, skin), i, b = __skelplayer_batch();
    if (b.open) {
        __skelplayer_no(undefined, "a clip can't be recorded inside a batch");
        return undefined;
    }
    var clip = { __clip: true, skeleton: skeleton, buffer: vertex_create_buffer(), frames: [], count: n, duration: d, rate: d > 0 ? n / d : 1, own: !own_shader, freed: false };
    skelplayer_play(ch, animation, true, 0);
    // One round first, so that hair and cloth swing as they do in the middle of a loop.
    repeat (n) skelplayer_update(ch, d / n);
    vertex_begin(clip.buffer, own_shader ? b.plain : b.format);
    var rec = { open: true, own: !own_shader, recording: true, vb: clip.buffer, format: b.format, texture: undefined, mode: -1, count: 0, first: 0, pieces: [], filter: false, now_filter: false, sent: 0, page: undefined, verts: [], mask: __skelplayer_mask_space() };
    for (i = 0; i < n; i++) {
        rec.pieces = [];
        rec.texture = undefined;
        rec.mode = -1;
        __skelplayer_emit(rec, ch, __skelplayer_room(ch));
        __skelplayer_send(rec);
        array_push(clip.frames, rec.pieces);
        skelplayer_update(ch, d / n);
    }
    vertex_end(clip.buffer);
    if (rec.first > 0) vertex_freeze(clip.buffer);
    skelplayer_destroy(ch);
    return clip;
}

/// Call before drawing many clips, and skelplayer_clip_end after them: the shader is then set once for all of them.
function skelplayer_clip_begin() {
    skelplayer_batch_begin();
}

/// Ends what skelplayer_clip_begin started.
function skelplayer_clip_end() {
    skelplayer_batch_end();
    matrix_set(matrix_world, matrix_build_identity());
}

/// Draws a recorded clip as it is `time` seconds after its start.
function skelplayer_clip_draw(clip, time, xx, yy, xscale = 1, yscale = 1, angle = 0, colour = c_white, alpha = 1, loop = true) {
    static m = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
    if (clip == undefined || clip.freed) return;
    var b = __skelplayer_batch(), alone = !b.open, f = floor(time * clip.rate), pieces, i, p, c = 1, s = 0;
    if (alone) skelplayer_clip_begin();
    if (clip.own != b.own) {
        // The corners of the two kinds differ: drawn with the wrong shader they would be garbage.
        __skelplayer_no(undefined, clip.own ? "this clip was recorded without own_shader, but a shader of the game is set" : "this clip was recorded with own_shader, but no shader of the game is set");
        if (alone) skelplayer_clip_end();
        return;
    }
    f = loop ? f - clip.count * floor(f / clip.count) : clamp(f, 0, clip.count - 1);
    if (angle != 0) {
        c = cos(angle * __SKP_RAD);
        s = sin(angle * __SKP_RAD);
    }
    m[0] = c * xscale;
    m[1] = -s * xscale;
    m[4] = s * yscale;
    m[5] = c * yscale;
    m[12] = xx;
    m[13] = yy;
    matrix_set(matrix_world, m);
    if (b.own) shader_set_uniform_f(b.u_tint, colour_get_red(colour) / 255, colour_get_green(colour) / 255, colour_get_blue(colour) / 255, alpha);
    pieces = clip.frames[f];
    for (i = 0; i < array_length(pieces); i++) {
        p = pieces[i];   // [page, mode, first vertex, number of vertices]
        __skelplayer_state(b, p[0], p[1]);
        vertex_submit_ext(clip.buffer, pr_trianglelist, p[0].texture, p[2], p[3]);
        b.sent++;
    }
    if (b.own) shader_set_uniform_f(b.u_tint, 1, 1, 1, 1);
    if (alone) skelplayer_clip_end();
}

/// Frees the memory of a recorded clip.
function skelplayer_clip_free(clip) {
    if (clip == undefined || clip.freed) return;
    vertex_delete_buffer(clip.buffer);
    clip.freed = true;
    clip.frames = [];
}

// ---- private ----------------------------------------------------------------------------------------

/// The one batch of the library, made when it is first used.
function __skelplayer_batch() {
    static b = undefined;
    if (b == undefined) {
        // For the player's own shader: x, y, u, v together, then colour, dark colour and alpha as three numbers. Two calls for a corner
        // instead of four: the calls are what drawing costs. For other shaders: the ordinary vertices of a sprite.
        vertex_format_begin();
        vertex_format_add_custom(vertex_type_float4, vertex_usage_position);
        vertex_format_add_custom(vertex_type_float3, vertex_usage_texcoord);
        var both = vertex_format_end();
        vertex_format_begin();
        vertex_format_add_position();
        vertex_format_add_colour();
        vertex_format_add_texcoord();
        var plain = vertex_format_end();
        b = { open: false, own: true, recording: false, vb: vertex_create_buffer(), format: both, plain: plain, texture: undefined, page: undefined, mode: -1, count: 0, first: 0, pieces: [], sent: 0, filter: false, now_filter: false, blend: 0,
            verts: [], mask: __skelplayer_mask_space(), u_tint: shader_get_uniform(shd_skelplayer, "u_tint"), u_page: shader_get_uniform(shd_skelplayer, "u_page"), sprite_page: { sprite: -1, texture: -1, pma: false, filter: undefined } };
    }
    return b;
}

/// Blend mode, filter and kind of page for the next draw call.
function __skelplayer_state(b, page, mode) {
    if (b.own) {
        // The shader multiplies by alpha itself, so every mode is right, also on surfaces.
        switch (mode) {
            case 0: gpu_set_blendmode_ext(bm_one, bm_inv_src_alpha); break;
            case 1: gpu_set_blendmode_ext(bm_one, bm_one); break;
            case 2: gpu_set_blendmode_ext(bm_dest_colour, bm_inv_src_alpha); break;
            case 3: gpu_set_blendmode_ext(bm_one, bm_inv_src_colour); break;
        }
        shader_set_uniform_f(b.u_page, page.pma ? 1 : 0);
    }
    else {
        switch (mode) {
            case 0: gpu_set_blendmode_ext(page.pma ? bm_one : bm_src_alpha, bm_inv_src_alpha); break;
            case 1: gpu_set_blendmode_ext(page.pma ? bm_one : bm_src_alpha, bm_one); break;
            case 2: gpu_set_blendmode_ext(bm_dest_colour, bm_inv_src_alpha); break;
            case 3: gpu_set_blendmode_ext(bm_one, bm_inv_src_colour); break;
        }
    }
    var f = page.filter ?? b.filter;
    if (f != b.now_filter) {
        gpu_set_texfilter(f);
        b.now_filter = f;
    }
}

/// Sends the vertices written so far.
function __skelplayer_send(b) {
    if (b.count == 0) return;
    if (b.recording) {
        array_push(b.pieces, [b.page, b.mode, b.first, b.count]);
        b.first += b.count;
        b.count = 0;
        return;
    }
    vertex_end(b.vb);
    __skelplayer_state(b, b.page, b.mode);
    vertex_submit(b.vb, pr_trianglelist, b.texture);
    b.sent++;
    b.count = 0;
}

/// Makes the batch ready for a page and blend mode.
function __skelplayer_open(b, page, mode) {
    if (b.count > 0 && (b.mode != mode || b.texture != page.texture || b.page.pma != page.pma)) __skelplayer_send(b);
    b.page = page;
    b.texture = page.texture;
    b.mode = mode;
    if (b.count == 0 && !b.recording) vertex_begin(b.vb, b.own ? b.format : b.plain);
}

/// Writes a character into a batch. `m` holds the matrices of its bones in the room.
function __skelplayer_emit(b, ch, m) {
    var sk = ch.skeleton, order = ch.order, n = array_length(order), si, s, att, f, page, i, w, v, uv, tris, count, c, al, o, d, mode, k, xx, yy;
    var col = ch.col, dk = ch.dark, has_dark = sk.slot_has_dark, blends = sk.slot_blend, bones = sk.slot_bone, pages = sk.pages, vb = b.vb, own = b.own, verts = b.verts, table = ch.table, shown = ch.att;
    var cr = colour_get_red(ch.colour), cg = colour_get_green(ch.colour), cb = colour_get_blue(ch.colour), ca = ch.alpha, plain = ch.colour == c_white;
    var mask = undefined, mask_end = -1, extras = ch.extras, r, g, bl, ac;
    if (ca <= 0) return;
    for (si = 0; si < n; si++) {
        s = order[si];
        i = shown[s];
        att = i < 0 ? undefined : table[s][i];
        if (att != undefined) {
            if (att.kind <= __SKP_MESH) {
                f = att.frames[att.sequence == undefined ? 0 : clamp(ch.seq[s] < 0 ? att.sequence.setup : ch.seq[s], 0, att.sequence.count - 1)];
                o = s * 4;
                al = col[o + 3] * ca;
                if (att.tinted) al *= att.colour[3];
                if (f != undefined && al > 0) {
                    r = col[o];
                    g = col[o + 1];
                    bl = col[o + 2];
                    if (att.tinted) {
                        ac = att.colour;
                        r *= ac[0];
                        g *= ac[1];
                        bl *= ac[2];
                    }
                    if (plain && r >= 1 && g >= 1 && bl >= 1) c = c_white;
                    else c = make_colour_rgb(clamp(r, 0, 1) * cr, clamp(g, 0, 1) * cg, clamp(bl, 0, 1) * cb);
                    if (al > 1) al = 1;
                    d = 0;
                    if (has_dark[s]) {
                        o = s * 3;
                        d = make_colour_rgb(clamp(dk[o], 0, 1) * cr, clamp(dk[o + 1], 0, 1) * cg, clamp(dk[o + 2], 0, 1) * cb);
                    }
                    page = pages[f[0]];
                    mode = blends[s];
                    if (b.count == 0 || b.mode != mode || b.texture != page.texture) __skelplayer_open(b, page, mode);
                    uv = f[2];
                    if (f[1] != undefined) {
                        // A picture: four corners on one bone.
                        v = f[1];
                        w = bones[s] * 6;
                        var ma = m[w], mb = m[w + 1], mc = m[w + 2], md = m[w + 3], mx = m[w + 4], my = m[w + 5];
                        var x0 = ma * v[0] + mc * v[1] + mx, y0 = mb * v[0] + md * v[1] + my, x2 = ma * v[4] + mc * v[5] + mx, y2 = mb * v[4] + md * v[5] + my;
                        var x1 = ma * v[2] + mc * v[3] + mx, y1 = mb * v[2] + md * v[3] + my, x3 = ma * v[6] + mc * v[7] + mx, y3 = mb * v[6] + md * v[7] + my;
                        if (mask == undefined) {
                            if (own) {
                                vertex_float4(vb, x0, y0, uv[0], uv[1]); vertex_float3(vb, c, d, al);
                                vertex_float4(vb, x1, y1, uv[2], uv[3]); vertex_float3(vb, c, d, al);
                                vertex_float4(vb, x2, y2, uv[4], uv[5]); vertex_float3(vb, c, d, al);
                                vertex_float4(vb, x0, y0, uv[0], uv[1]); vertex_float3(vb, c, d, al);
                                vertex_float4(vb, x2, y2, uv[4], uv[5]); vertex_float3(vb, c, d, al);
                                vertex_float4(vb, x3, y3, uv[6], uv[7]); vertex_float3(vb, c, d, al);
                            }
                            else {
                                vertex_position(vb, x0, y0); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[0], uv[1]);
                                vertex_position(vb, x1, y1); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[2], uv[3]);
                                vertex_position(vb, x2, y2); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[4], uv[5]);
                                vertex_position(vb, x0, y0); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[0], uv[1]);
                                vertex_position(vb, x2, y2); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[4], uv[5]);
                                vertex_position(vb, x3, y3); vertex_colour(vb, c, al); vertex_texcoord(vb, uv[6], uv[7]);
                            }
                            b.count += 6;
                        }
                        else {
                            verts[0] = x0; verts[1] = y0; verts[2] = x1; verts[3] = y1; verts[4] = x2; verts[5] = y2; verts[6] = x3; verts[7] = y3;
                            __skelplayer_masked(b, mask, verts, uv, undefined, c, al, d);
                        }
                    }
                    else {
                        __skelplayer_vertices(ch, s, att, verts, m);
                        tris = att.tris;
                        count = array_length(tris);
                        if (mask == undefined) {
                            if (own) {
                                for (i = 0; i < count; i++) {
                                    k = tris[i] * 2;
                                    vertex_float4(vb, verts[k], verts[k + 1], uv[k], uv[k + 1]);
                                    vertex_float3(vb, c, d, al);
                                }
                            }
                            else {
                                for (i = 0; i < count; i++) {
                                    k = tris[i] * 2;
                                    vertex_position(vb, verts[k], verts[k + 1]);
                                    vertex_colour(vb, c, al);
                                    vertex_texcoord(vb, uv[k], uv[k + 1]);
                                }
                            }
                            b.count += count;
                        }
                        else __skelplayer_masked(b, mask, verts, uv, tris, c, al, d);
                    }
                }
            }
            else if (att.kind == __SKP_CLIP) {
                mask = __skelplayer_mask(b.mask, ch, s, att, m);
                mask_end = att.end_slot;
            }
        }
        if (extras != undefined && extras[s] != undefined) for (i = 0; i < array_length(extras[s]); i++) __skelplayer_emit_sprite(b, extras[s][i], bones[s] * 6, m, ca);
        if (mask != undefined && mask_end == s) mask = undefined;
    }
}

/// One corner.
function __skelplayer_corner(b, xx, yy, u, v, c, al, d) {
    if (b.own) {
        vertex_float4(b.vb, xx, yy, u, v);
        vertex_float3(b.vb, c, d, al);
        return;
    }
    vertex_position(b.vb, xx, yy);
    vertex_colour(b.vb, c, al);
    vertex_texcoord(b.vb, u, v);
}

/// A sprite of the game on a bone.
function __skelplayer_emit_sprite(b, e, w, m, alpha) {
    if (b.recording || !sprite_exists(e.sprite) || e.alpha * alpha <= 0) return;
    var u = sprite_get_uvs(e.sprite, e.image), sw = sprite_get_width(e.sprite), sh = sprite_get_height(e.sprite), page = b.sprite_page, tex = sprite_get_texture(e.sprite, e.image);
    if (b.count > 0) __skelplayer_send(b);
    page.texture = tex;
    __skelplayer_open(b, page, 0);
    var l = u[4] - sprite_get_xoffset(e.sprite), t = u[5] - sprite_get_yoffset(e.sprite), r = l + sw * u[6], d = t + sh * u[7], xs = [l, r, r, l, r, l], ys = [t, t, d, t, d, d], us = [u[0], u[2], u[2], u[0], u[2], u[0]], vs = [u[1], u[1], u[3], u[1], u[3], u[3]];
    var c = cos(e.angle * __SKP_RAD), s = sin(e.angle * __SKP_RAD), i, xx, yy, p, q;
    for (i = 0; i < 6; i++) {
        p = xs[i] * e.xscale;
        q = -ys[i] * e.yscale;   // sprites are Y down, bones Y up
        xx = p * c - q * s + e.x;
        yy = p * s + q * c + e.y;
        p = m[w] * xx + m[w + 2] * yy + m[w + 4];
        q = m[w + 1] * xx + m[w + 3] * yy + m[w + 5];
        __skelplayer_corner(b, p, q, us[i], vs[i], e.colour, e.alpha * alpha, 0);
    }
    b.count += 6;
    __skelplayer_send(b);
}

// ---- private: masks ---------------------------------------------------------------------------------

function __skelplayer_mask_space() {
    return { points: [], parts: [], turn: 1, inverse: false };
}

/// The mask of a slot as it is now: its corners, and the convex pieces it is made of as lists of corner numbers.
/// Splitting a shape is slow, so it is done once. Only a shape that bends is split again when the old pieces no longer fit.
function __skelplayer_mask(mask, ch, slot, att, m) {
    var p = mask.points, n = att.count, area = 0, i, j;
    __skelplayer_vertices(ch, slot, att, p, m);
    for (i = 0; i < n; i++) {
        j = i + 1 < n ? i + 1 : 0;
        area += p[i * 2] * p[j * 2 + 1] - p[j * 2] * p[i * 2 + 1];
    }
    mask.turn = area < 0 ? -1 : 1;
    mask.inverse = att.inverse;
    if (att.parts == undefined) att.parts = __skelplayer_convex(p, n, mask.turn);
    mask.parts = att.parts;
    if ((att.weighted || (ch.deform_used && att.deform >= 0)) && !__skelplayer_parts_fit(p, att.parts, mask.turn, abs(area))) mask.parts = __skelplayer_convex(p, n, mask.turn);
    return mask;
}

/// Whether pieces made for another pose of a shape still cover it: all convex, and together as big as the shape.
function __skelplayer_parts_fit(p, parts, turn, area) {
    var i, j, n, a, b, c, part, sum = 0;
    for (i = 0; i < array_length(parts); i++) {
        part = parts[i];
        n = array_length(part);
        for (j = 0; j < n; j++) {
            a = part[j];
            b = part[(j + 1) mod n];
            c = part[(j + 2) mod n];
            if (__skelplayer_side(p[a], p[a + 1], p[b], p[b + 1], p[c], p[c + 1]) * turn < -0.001) return false;
            sum += p[a] * p[b + 1] - p[b] * p[a + 1];
        }
    }
    return abs(sum * turn - area) <= 0.001 * area + 0.001;
}

/// Splits a shape (it may be hollow) into convex pieces: first triangles, then neighbours are joined while the result stays convex.
function __skelplayer_convex(p, n, turn) {
    var i, j, k, left = [], parts = [], a, b, c, q, ok, guard = 0;
    for (i = 0; i < n; i++) array_push(left, i * 2);
    while (array_length(left) > 3 && guard < 10000) {
        guard++;
        ok = false;
        n = array_length(left);
        for (k = 0; k < n; k++) {
            a = left[(k + n - 1) mod n];
            b = left[k];
            c = left[(k + 1) mod n];
            if (__skelplayer_side(p[a], p[a + 1], p[b], p[b + 1], p[c], p[c + 1]) * turn <= 0) continue;
            ok = true;
            for (i = 0; i < n && ok; i++) {
                q = left[i];
                if (q == a || q == b || q == c) continue;
                if (__skelplayer_side(p[a], p[a + 1], p[b], p[b + 1], p[q], p[q + 1]) * turn >= 0 && __skelplayer_side(p[b], p[b + 1], p[c], p[c + 1], p[q], p[q + 1]) * turn >= 0
                    && __skelplayer_side(p[c], p[c + 1], p[a], p[a + 1], p[q], p[q + 1]) * turn >= 0) ok = false;
            }
            if (!ok) continue;
            array_push(parts, [a, b, c]);
            array_delete(left, k, 1);
            break;
        }
        if (!ok) break;   // a shape that crosses itself: keep what there is
    }
    if (array_length(left) == 3) array_push(parts, [left[0], left[1], left[2]]);
    ok = true;
    while (ok && guard < 20000) {
        guard++;
        ok = false;
        for (i = 0; i < array_length(parts) && !ok; i++) for (j = i + 1; j < array_length(parts) && !ok; j++) {
            c = __skelplayer_join(p, parts[i], parts[j], turn);
            if (c == undefined) continue;
            parts[i] = c;
            array_delete(parts, j, 1);
            ok = true;
        }
    }
    return parts;
}

/// Two convex pieces as one, or undefined when they do not touch along an edge or the result is hollow.
function __skelplayer_join(p, one, two, turn) {
    var n = array_length(one), m = array_length(two), i, j, k, out, a, b, c;
    for (i = 0; i < n; i++) for (j = 0; j < m; j++) {
        if (one[i] != two[(j + 1) mod m] || one[(i + 1) mod n] != two[j]) continue;
        out = [];
        for (k = 1; k <= n; k++) array_push(out, one[(i + k) mod n]);
        for (k = 2; k < m; k++) array_push(out, two[(j + k) mod m]);
        n = array_length(out);
        for (k = 0; k < n; k++) {
            a = out[k];
            b = out[(k + 1) mod n];
            c = out[(k + 2) mod n];
            if (__skelplayer_side(p[a], p[a + 1], p[b], p[b + 1], p[c], p[c + 1]) * turn < 0) return undefined;
        }
        return out;
    }
    return undefined;
}

function __skelplayer_side(ax, ay, bx, by, cx, cy) {
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
}

/// The part of a polygon [x, y, u, v, ...] to the left of a line (or right of it, with `turn` -1). The polygon itself when all of it is, undefined when nothing is.
function __skelplayer_cut(poly, ax, ay, bx, by, turn) {
    static sides = [];
    var n = array_length(poly), dx = (bx - ax) * turn, dy = (by - ay) * turn, i, j, k, inside = 0, sp, sq, t, out;
    for (i = 0; i < n; i += 4) {
        sp = dx * (poly[i + 1] - ay) - dy * (poly[i] - ax);
        sides[i] = sp;
        if (sp >= 0) inside += 4;
    }
    if (inside == n) return poly;
    if (inside == 0) return undefined;
    out = [];
    for (i = 0; i < n; i += 4) {
        j = i + 4 < n ? i + 4 : 0;
        sp = sides[i];
        sq = sides[j];
        if (sp >= 0) array_push(out, poly[i], poly[i + 1], poly[i + 2], poly[i + 3]);
        if ((sp >= 0) != (sq >= 0)) {
            t = sp / (sp - sq);
            array_push(out, poly[i] + (poly[j] - poly[i]) * t, poly[i + 1] + (poly[j + 1] - poly[i + 1]) * t, poly[i + 2] + (poly[j + 2] - poly[i + 2]) * t, poly[i + 3] + (poly[j + 3] - poly[i + 3]) * t);
        }
    }
    return array_length(out) >= 12 ? out : undefined;
}

/// Triangles, or one picture when `tris` is undefined, as far as a mask lets them through.
function __skelplayer_masked(b, mask, v, uv, tris, c, al, d) {
    var i, j, k, e, o, q, r, n = tris == undefined ? 3 : array_length(tris), m = mask.parts, p = mask.points, turn = mask.turn, count = array_length(m), part, size, poly, cut, parts, next, vb = b.vb, t;
    for (i = 0; i < n; i += 3) {
        if (tris == undefined) poly = [v[0], v[1], uv[0], uv[1], v[2], v[3], uv[2], uv[3], v[4], v[5], uv[4], uv[5], v[6], v[7], uv[6], uv[7]];
        else {
            o = tris[i] * 2;
            q = tris[i + 1] * 2;
            r = tris[i + 2] * 2;
            poly = [v[o], v[o + 1], uv[o], uv[o + 1], v[q], v[q + 1], uv[q], uv[q + 1], v[r], v[r + 1], uv[r], uv[r + 1]];
        }
        parts = mask.inverse ? [poly] : [];
        for (j = 0; j < count; j++) {
            part = m[j];
            size = array_length(part);
            if (!mask.inverse) {
                cut = poly;
                for (e = 0; e < size && cut != undefined; e++) {
                    o = part[e];
                    q = part[e + 1 < size ? e + 1 : 0];
                    cut = __skelplayer_cut(cut, p[o], p[o + 1], p[q], p[q + 1], turn);
                }
                if (cut == undefined) continue;
                array_push(parts, cut);
                if (cut == poly) break;   // all of it lies in this piece
                continue;
            }
            // What lies outside every piece of the mask.
            next = [];
            for (k = 0; k < array_length(parts); k++) {
                poly = parts[k];
                for (e = 0; e < size && poly != undefined; e++) {
                    o = part[e];
                    q = part[e + 1 < size ? e + 1 : 0];
                    cut = __skelplayer_cut(poly, p[o], p[o + 1], p[q], p[q + 1], -turn);
                    if (cut != undefined) array_push(next, cut);
                    poly = __skelplayer_cut(poly, p[o], p[o + 1], p[q], p[q + 1], turn);
                }
            }
            parts = next;
        }
        for (j = 0; j < array_length(parts); j++) {
            poly = parts[j];
            for (k = 4; k + 4 < array_length(poly); k += 4) {
                for (e = 0; e < 3; e++) {
                    t = e == 0 ? 0 : k + (e - 1) * 4;
                    __skelplayer_corner(b, poly[t], poly[t + 1], poly[t + 2], poly[t + 3], c, al, d);
                }
                b.count += 3;
            }
        }
    }
    // Everything may have been cut away: an empty buffer must still be closed before the next begins.
    if (b.count == 0 && !b.recording) vertex_end(vb);
}
