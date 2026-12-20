// GMSkelPlayer: plays 2D skeleton characters in the JSON format that Rigby2D exports (3.8, 4.2 and 4.3).
// Not made or endorsed by the makers of Rigby2D. The maths is a port of its MIT / Apache-2.0 runtime: see LICENSE-THIRD-PARTY.txt.
//
//   skeleton = skelplayer_load("hero.json");        // once: hero.json, hero.atlas and its pictures are included files
//   hero = skelplayer_create(skeleton, x, y);       // for each character
//   skelplayer_play(hero, "walk");
//   skelplayer_update(hero);                        // Step
//   skelplayer_draw(hero);                          // Draw

// ---- loading ------------------------------------------------------------------------------------

/// Loads a skeleton with its atlas and pages from files. Returns the skeleton, or undefined (see skelplayer_get_error).
function skelplayer_load(json_file, atlas_file = undefined) {
    var g = __skelplayer_global(), json = __skelplayer_file(json_file);
    if (json == undefined) return undefined;
    atlas_file ??= filename_change_ext(json_file, ".atlas");
    var atlas = __skelplayer_file(atlas_file);
    if (atlas == undefined) return undefined;
    var sk = skelplayer_load_string(json, atlas, string_copy(atlas_file, 1, max(string_last_pos("/", atlas_file), string_last_pos("\\", atlas_file))));
    if (sk != undefined) sk.name = filename_change_ext(filename_name(json_file), "");
    else g.error = filename_name(json_file) + ": " + g.error;
    return sk;
}

/// Loads a skeleton from text. `pages` is the folder of the pages, one sprite, or a list of sprites in the order of the atlas.
function skelplayer_load_string(json, atlas, pages) {
    var sk = __skelplayer_parse(json);
    if (sk == undefined) return undefined;
    var ok = false;
    try {
        ok = __skelplayer_use_atlas(sk, atlas, pages);
    }
    catch (e) {
        __skelplayer_global().error = is_struct(e) ? e.message : string(e);
    }
    if (!ok) {
        skelplayer_free(sk);
        return undefined;
    }
    sk.warnings = __skelplayer_global().warnings;
    return sk;
}

/// Loads a skeleton from buffers that hold the JSON and the atlas. The buffers stay yours.
function skelplayer_load_buffer(json_buffer, atlas_buffer, pages) {
    if (!buffer_exists(json_buffer) || !buffer_exists(atlas_buffer)) {
        __skelplayer_global().error = "a buffer does not exist";
        return undefined;
    }
    return skelplayer_load_string(__skelplayer_buffer_text(json_buffer), __skelplayer_buffer_text(atlas_buffer), pages);
}

/// Loads a skeleton file with single pictures instead of an atlas: `images` is a folder, or a struct with a sprite for each picture name.
function skelplayer_load_images(json_file, images) {
    var json = __skelplayer_file(json_file);
    if (json == undefined) return undefined;
    var sk = __skelplayer_parse(json), i, n, s;
    if (sk == undefined) return undefined;
    sk.name = filename_change_ext(filename_name(json_file), "");
    var names = __skelplayer_image_names(sk);
    if (is_string(images) && images != "" && string_char_at(images, string_length(images)) != "/" && string_char_at(images, string_length(images)) != "\\") images += "/";
    for (i = 0; i < array_length(names); i++) {
        n = names[i];
        s = undefined;
        if (is_string(images)) {
            if (file_exists(images + n + ".png")) s = __skelplayer_add_sprite(sk, images + n + ".png");
        }
        else s = images[$ n];
        if (s == undefined || !sprite_exists(s)) {
            __skelplayer_warn("there is no picture '" + n + "'");
            continue;
        }
        var w = sprite_get_width(s), h = sprite_get_height(s);
        array_push(sk.pages, { sprite: s, width: w, height: h, pma: false, filter: undefined, uvs: undefined, texture: -1 });
        sk.images[$ "k:" + n] = { page: array_length(sk.pages) - 1, x: 0, y: 0, w: w, h: h, dx: 0, dy: 0, ow: w, oh: h, turn: 0, whole: true };
    }
    sk.warnings = __skelplayer_global().warnings;
    return sk;
}

/// Whether the pictures have arrived. In a browser that takes a moment; elsewhere it is true at once. Drawing before that shows nothing.
function skelplayer_is_ready(skeleton) {
    if (!__skelplayer_is_sk(skeleton)) return false;
    return skeleton.textures_done || __skelplayer_textures(skeleton);
}

/// Frees a skeleton and the pictures it loaded (not sprites that you passed in). Its characters and clips can't be used after this.
function skelplayer_free(skeleton) {
    if (!__skelplayer_is_sk(skeleton)) return;
    for (var i = 0; i < array_length(skeleton.own); i++) if (sprite_exists(skeleton.own[i])) sprite_delete(skeleton.own[i]);
    skeleton.own = [];
    skeleton.freed = true;
}

/// Things in the file that were left out, as a list of sentences.
function skelplayer_get_warnings(skeleton) {
    return __skelplayer_is_sk(skeleton) ? skeleton.warnings : [];
}

/// Names of the animations.
function skelplayer_get_animations(skeleton) {
    return __skelplayer_is_sk(skeleton) ? __skelplayer_copy(skeleton.anim_names) : [];
}

/// Names of the skins.
function skelplayer_get_skins(skeleton) {
    return __skelplayer_is_sk(skeleton) ? __skelplayer_copy(skeleton.skin_names) : [];
}

/// Names of the bones, parents first.
function skelplayer_get_bones(skeleton) {
    return __skelplayer_is_sk(skeleton) ? __skelplayer_copy(skeleton.bone_names) : [];
}

/// Names of the slots, in the order they are drawn at the start.
function skelplayer_get_slots(skeleton) {
    return __skelplayer_is_sk(skeleton) ? __skelplayer_copy(skeleton.slot_names) : [];
}

/// Names of the events that animations can send.
function skelplayer_get_events(skeleton) {
    return __skelplayer_is_sk(skeleton) ? __skelplayer_copy(skeleton.event_names) : [];
}

/// Names of the attachments that a slot can show, over all skins.
function skelplayer_get_attachments(skeleton, slot) {
    if (!__skelplayer_is_sk(skeleton)) return [];
    var i = __skelplayer_find(skeleton.slot_index, slot);
    return i < 0 ? [] : __skelplayer_copy(skeleton.att_names[i]);
}

/// Length of an animation in seconds, or -1.
function skelplayer_get_duration(skeleton, animation) {
    var i = __skelplayer_is_sk(skeleton) ? __skelplayer_find(skeleton.anim_index, animation) : -1;
    return i < 0 ? -1 : skeleton.anims[i].duration;
}

/// The format version written in the file, such as "4.2.43".
function skelplayer_get_format(skeleton) {
    return __skelplayer_is_sk(skeleton) ? skeleton.version : "";
}

// ---- characters ---------------------------------------------------------------------------------

/// One character on screen. These fields are yours to change: x, y, xscale, yscale, angle, colour, alpha.
function SkelPlayerCharacter(_skeleton, _x, _y) constructor {
    skeleton = _skeleton;
    x = _x;
    y = _y;
    xscale = 1;
    yscale = 1;
    angle = 0;
    colour = c_white;
    alpha = 1;

    rate = 1;
    tracks = [];
    notes = [];
    calls = {};
    machine = undefined;
    physics_dt = 0;

    loc = array_create(_skeleton.bone_count * 7, 0);
    app = array_create(_skeleton.bone_count * 7, 0);
    wm = array_create(_skeleton.bone_count * 6, 0);
    rm = array_create(_skeleton.bone_count * 6, 0);
    inh = array_create(_skeleton.bone_count, 0);
    flag = array_create(_skeleton.bone_count, 0);
    one = [0];
    att = array_create(_skeleton.slot_count, -1);
    col = array_create(_skeleton.slot_count * 4, 1);
    dark = array_create(_skeleton.slot_count * 3, 0);
    seq = array_create(_skeleton.slot_count, -1);
    seq_used = false;
    order = _skeleton.order;
    deform = array_create(_skeleton.deform_count, undefined);
    deform_own = array_create(_skeleton.deform_count, undefined);
    deform_used = false;
    ik = array_create(array_length(_skeleton.ik) * 5, 0);
    con = [];
    for (var i = 0; i < array_length(_skeleton.con); i++) array_push(con, __skelplayer_copy(_skeleton.con_setup[i]));
    sims = [];
    repeat (_skeleton.physics_count) array_push(sims, array_create(14, 0));

    skins = [];
    skin_cons = {};
    table = [];

    moves = [];
    forced = [];
    tints = [];
    pinned = [];
    extras = undefined;

    room_ok = false;
    room_key = [0, 0, 0, 0, 0];
    room_m = [1, 0, 0, -1, 0, 0];
    seen_x = _x;
    seen_y = _y;
}

/// Makes a character. Any number can share one skeleton.
function skelplayer_create(skeleton, xx, yy, skin = undefined) {
    if (!__skelplayer_is_sk(skeleton)) {
        __skelplayer_global().error = "skelplayer_create needs a loaded skeleton";
        return undefined;
    }
    var ch = new SkelPlayerCharacter(skeleton, xx, yy);
    skelplayer_set_skin(ch, skin ?? []);
    __skelplayer_pose_reset(ch);
    __skelplayer_solve(ch, 0);
    return ch;
}

/// Plays an animation on a track. Fades from what the track showed over `mix` seconds. Asking again for the loop that is playing does nothing, unless `restart`.
/// Track 0 is the whole body; a higher track is laid over the lower ones and changes only what its animation moves.
function skelplayer_play(ch, animation, loop = true, mix = 0.15, track = 0, restart = false) {
    if (!__skelplayer_is_ch(ch)) return false;
    ch.machine = undefined;
    if (!restart && loop && track >= 0 && track < array_length(ch.tracks) && ch.tracks[track] != undefined) {
        var now = ch.tracks[track];
        if (now.loop && now.name == animation && now.leaving < 0 && array_length(now.queue) == 0) return true;
    }
    return __skelplayer_play(ch, animation, loop, mix, track) != undefined;
}

/// Plays an animation one time over the others, then fades out and frees the track: a shot, a wave, a hit.
function skelplayer_play_once(ch, animation, track = 1, mix = 0.1) {
    if (!__skelplayer_is_ch(ch)) return false;
    ch.machine = undefined;
    var e = __skelplayer_play(ch, animation, false, mix, track);
    if (e == undefined) return false;
    e.once = mix;
    return true;
}

/// Plays an animation after the one that is playing: when that ends (a loop: at the end of its first round), or `delay` seconds after it started.
function skelplayer_queue(ch, animation, loop = true, mix = 0.15, track = 0, delay = undefined) {
    if (!__skelplayer_is_ch(ch)) return false;
    var now = track >= 0 && track < array_length(ch.tracks) ? ch.tracks[track] : undefined, i = __skelplayer_find(ch.skeleton.anim_index, animation);
    if (now == undefined) return skelplayer_play(ch, animation, loop, mix, track);
    if (i < 0) return __skelplayer_no(ch, "there is no animation '" + string(animation) + "'");
    array_push(now.queue, __skelplayer_entry(track, i, animation, loop, mix, delay));
    return true;
}

/// Stops a track, or every track when none is given. With `mix`, its influence fades out over that many seconds.
function skelplayer_stop(ch, track = undefined, mix = 0) {
    if (!__skelplayer_is_ch(ch)) return;
    for (var i = 0; i < array_length(ch.tracks); i++) {
        var e = ch.tracks[i];
        if (e == undefined || (track != undefined && track != i)) continue;
        if (mix > 0) {
            if (e.leaving < 0) {
                e.leaving = mix;
                e.leave_time = mix;
                e.queue = [];
            }
            continue;
        }
        if (e.previous != undefined) __skelplayer_note(ch, "end", e.previous);
        __skelplayer_note(ch, "end", e);
        for (var k = 0; k < array_length(e.queue); k++) __skelplayer_note(ch, "end", e.queue[k]);
        ch.tracks[i] = undefined;
    }
}

/// Name of the animation on a track, or "".
function skelplayer_get_animation(ch, track = 0) {
    var e = __skelplayer_track(ch, track);
    return e == undefined ? "" : e.name;
}

/// Seconds into the animation on a track (a loop starts again at 0).
function skelplayer_get_time(ch, track = 0) {
    var e = __skelplayer_track(ch, track);
    if (e == undefined) return 0;
    var d = ch.skeleton.anims[e.anim].duration;
    return e.loop && d > 0 ? __skelplayer_loop_time(e.time, d) : min(e.time, d);
}

/// Jumps to a time in the animation, without firing the events on the way.
function skelplayer_set_time(ch, time, track = 0) {
    var e = __skelplayer_track(ch, track);
    if (e == undefined) return;
    e.time = max(0, time);
    e.fresh = time <= 0;
}

/// Whether an animation that does not loop has reached its end (true as well when the track is empty).
function skelplayer_is_finished(ch, track = 0) {
    var e = __skelplayer_track(ch, track);
    return e == undefined || (!e.loop && e.time >= ch.skeleton.anims[e.anim].duration);
}

/// Speed of everything the character plays, 1 = as drawn. With a track: the speed of that track only, until it plays something else.
function skelplayer_set_speed(ch, factor, track = undefined) {
    if (!__skelplayer_is_ch(ch)) return;
    if (track == undefined) ch.rate = max(0, factor);
    else {
        var e = __skelplayer_track(ch, track);
        if (e != undefined) e.rate = max(0, factor);
    }
}

/// How strongly a track counts, 0 to 1.
function skelplayer_set_track_alpha(ch, track, amount) {
    var e = __skelplayer_track(ch, track);
    if (e != undefined) e.alpha = clamp(amount, 0, 1);
}

/// Calls func(character, info) when something happens. Kinds: "event" (an event in an animation), "start", "complete" (reached its end, every round of a loop), "end" (left its track);
/// with a state machine also "enter", "leave", "blend_start" and "blend_end". The pose is up to date when it runs. undefined removes it.
function skelplayer_on(ch, kind, func) {
    if (__skelplayer_is_ch(ch)) ch.calls[$ "k:" + kind] = func;
}

/// Moves a character on by `dt` seconds (the real time since the last step) and works out its pose.
/// With `pose` false only the time moves on, which is cheap: for characters that nobody sees. Their events still come.
function skelplayer_update(ch, dt = delta_time / 1000000, pose = true) {
    if (!__skelplayer_is_ch(ch)) return;
    dt = max(0, dt) * ch.rate;
    if (ch.machine != undefined) __skelplayer_machine_update(ch, dt);
    else __skelplayer_advance(ch, dt);
    ch.physics_dt = min(ch.physics_dt + dt, 2);
    if (pose) {
        __skelplayer_pose_reset(ch);
        if (ch.machine != undefined) __skelplayer_machine_pose(ch, ch.physics_dt);
        else __skelplayer_apply_tracks(ch);
        __skelplayer_finish(ch);
    }
    if (array_length(ch.notes)) __skelplayer_tell(ch);
}

/// Forgets a character: lets go of what was attached to it. Its memory is freed when nothing refers to it any more.
function skelplayer_destroy(ch) {
    if (!is_struct(ch) || !is_instanceof(ch, SkelPlayerCharacter)) return;
    ch.pinned = [];
    ch.extras = undefined;
    ch.calls = {};
    ch.tracks = [];
    ch.machine = undefined;
    ch.skeleton = undefined;
}

// ---- skins, slots -------------------------------------------------------------------------------

/// Puts on a skin, or several at once as a list: the later ones win. What none of them has comes from the skin "default".
function skelplayer_set_skin(ch, skin) {
    if (!__skelplayer_is_ch(ch)) return false;
    var sk = ch.skeleton, list = is_array(skin) ? skin : [skin], found = [], i, j, k, ok = true;
    for (i = 0; i < array_length(list); i++) {
        k = __skelplayer_find(sk.skin_index, list[i]);
        if (k < 0) ok = __skelplayer_no(ch, "there is no skin '" + string(list[i]) + "'");
        else array_push(found, k);
    }
    ch.skins = found;
    ch.skin_cons = {};
    var table = [];
    for (i = 0; i < sk.slot_count; i++) array_push(table, array_create(array_length(sk.att_names[i]), undefined));
    for (j = -1; j < array_length(found); j++) {
        var from = sk.skins[j < 0 ? 0 : found[j]];
        for (i = 0; i < sk.slot_count; i++) {
            var row = from.atts[i];
            if (row != undefined) for (k = 0; k < array_length(row); k++) if (row[k] != undefined) table[i][k] = row[k];
        }
        if (j >= 0) for (k = 0; k < array_length(from.constraints); k++) ch.skin_cons[$ "k:" + from.constraints[k]] = 1;
    }
    ch.table = table;
    return ok;
}

/// Shows an attachment in a slot whatever the animation says ("" for nothing), until skelplayer_clear_attachment.
function skelplayer_set_attachment(ch, slot, attachment) {
    var s = __skelplayer_slot_of(ch, slot);
    if (s < 0) return false;
    var aid = attachment == "" ? -1 : __skelplayer_find(ch.skeleton.att_index[s], attachment);
    if (aid < 0 && attachment != "") return __skelplayer_no(ch, "the slot '" + slot + "' has no attachment '" + string(attachment) + "'");
    skelplayer_clear_attachment(ch, slot);
    array_push(ch.forced, [s, aid]);
    ch.att[s] = aid;
    return true;
}

/// Gives a slot back to the animations.
function skelplayer_clear_attachment(ch, slot) {
    var s = __skelplayer_slot_of(ch, slot);
    for (var i = array_length(s < 0 ? [] : ch.forced) - 1; i >= 0; i--) if (ch.forced[i][0] == s) array_delete(ch.forced, i, 1);
}

/// Name of the attachment a slot shows now, or "".
function skelplayer_get_attachment(ch, slot) {
    var s = __skelplayer_slot_of(ch, slot);
    return s < 0 || ch.att[s] < 0 ? "" : ch.skeleton.att_names[s][ch.att[s]];
}

/// Tints a slot over what the animation does. White and 1 take the tint away.
function skelplayer_set_slot_colour(ch, slot, colour, alpha = 1) {
    var s = __skelplayer_slot_of(ch, slot);
    if (s < 0) return false;
    for (var i = array_length(ch.tints) - 1; i >= 0; i--) if (ch.tints[i][0] == s) array_delete(ch.tints, i, 1);
    if (colour != c_white || alpha != 1) array_push(ch.tints, [s, colour_get_red(colour) / 255, colour_get_green(colour) / 255, colour_get_blue(colour) / 255, alpha]);
    return true;
}

// ---- bones --------------------------------------------------------------------------------------

/// Where a bone is in the room: [x, y]. `along` and `side` are a point in the bone's own space, in the units of the drawing.
function skelplayer_bone_get_position(ch, bone, along = 0, side = 0) {
    var b = __skelplayer_bone_of(ch, bone) * 6;
    if (b < 0) return [0, 0];
    var m = __skelplayer_room(ch);
    return [m[b] * along + m[b + 2] * side + m[b + 4], m[b + 1] * along + m[b + 3] * side + m[b + 5]];
}

/// Direction of a bone in the room, in GameMaker's degrees (0 right, 90 up).
function skelplayer_bone_get_angle(ch, bone) {
    var b = __skelplayer_bone_of(ch, bone) * 6;
    if (b < 0) return 0;
    var m = __skelplayer_room(ch);
    return point_direction(0, 0, m[b], m[b + 1]);
}

/// Size of a bone in the room: [along it, across it]. The second is negative when it is mirrored.
function skelplayer_bone_get_scale(ch, bone) {
    var b = __skelplayer_bone_of(ch, bone) * 6;
    if (b < 0) return [1, 1];
    var m = __skelplayer_room(ch), mirrored = m[b] * m[b + 3] - m[b + 1] * m[b + 2] > 0;
    return [point_distance(0, 0, m[b], m[b + 1]), point_distance(0, 0, m[b + 2], m[b + 3]) * (mirrored ? -1 : 1)];
}

/// Holds a bone at a place in the room. It works from the next update, before IK, so a foot or hand target pulls its limb along. `mix` 0 to 1 mixes with the animation.
function skelplayer_bone_set_position(ch, bone, xx, yy, mix = 1) {
    var m = __skelplayer_move(ch, bone);
    if (m == undefined) return false;
    m.place = [xx, yy, mix];
    return true;
}

/// Turns a bone to a direction in the room.
function skelplayer_bone_set_angle(ch, bone, direction, mix = 1) {
    var m = __skelplayer_move(ch, bone);
    if (m == undefined) return false;
    m.direction = [direction, mix];
    m.look = undefined;
    return true;
}

/// Points a bone at a place in the room. `offset` is added in degrees, for a bone that does not point where it looks.
function skelplayer_bone_look_at(ch, bone, xx, yy, mix = 1, offset = 0) {
    var m = __skelplayer_move(ch, bone);
    if (m == undefined) return false;
    m.look = [xx, yy, mix, offset];
    m.direction = undefined;
    return true;
}

/// Adds to what the animation does: degrees counter-clockwise (as drawn), and factors for the size.
function skelplayer_bone_adjust(ch, bone, degrees, xscale = 1, yscale = 1) {
    var m = __skelplayer_move(ch, bone);
    if (m == undefined) return false;
    m.adjust = [degrees, xscale, yscale];
    return true;
}

/// Gives a bone back to the animations. Without a bone: all of them.
function skelplayer_bone_release(ch, bone = undefined) {
    if (!__skelplayer_is_ch(ch)) return;
    if (bone == undefined) {
        ch.moves = [];
        return;
    }
    var b = __skelplayer_bone_of(ch, bone);
    for (var i = array_length(ch.moves) - 1; i >= 0; i--) if (ch.moves[i].bone == b) array_delete(ch.moves, i, 1);
}

/// Keeps an instance on a bone: after each update its x and y are set, and its image_angle when `turn` is true.
function skelplayer_attach_instance(ch, bone, instance, along = 0, side = 0, turn = true) {
    var b = __skelplayer_bone_of(ch, bone);
    if (b < 0) return false;
    skelplayer_detach_instance(ch, instance);
    array_push(ch.pinned, { bone: b, who: instance, along: along, side: side, turn: turn });
    __skelplayer_pin(ch);
    return true;
}

/// Lets an attached instance go. A destroyed instance is let go by itself.
function skelplayer_detach_instance(ch, instance) {
    if (!__skelplayer_is_ch(ch)) return;
    for (var i = array_length(ch.pinned) - 1; i >= 0; i--) if (ch.pinned[i].who == instance) array_delete(ch.pinned, i, 1);
}

/// Draws a sprite with the character, right after a slot, in the place of that slot's bone. Returns a struct whose fields you can change: sprite, image, x, y, xscale, yscale, angle, colour, alpha.
function skelplayer_attach_sprite(ch, slot, sprite, image = 0, xx = 0, yy = 0, xscale = 1, yscale = 1, angle = 0) {
    var s = __skelplayer_slot_of(ch, slot);
    if (s < 0 || !sprite_exists(sprite)) return undefined;
    ch.extras ??= array_create(ch.skeleton.slot_count, undefined);
    ch.extras[s] ??= [];
    var e = { sprite: sprite, image: image, x: xx, y: yy, xscale: xscale, yscale: yscale, angle: angle, colour: c_white, alpha: 1 };
    array_push(ch.extras[s], e);
    return e;
}

/// Takes an attached sprite away again: pass what skelplayer_attach_sprite returned.
function skelplayer_detach_sprite(ch, attached) {
    if (!__skelplayer_is_ch(ch) || ch.extras == undefined) return;
    for (var i = 0; i < array_length(ch.extras); i++) if (ch.extras[i] != undefined) {
        for (var k = array_length(ch.extras[i]) - 1; k >= 0; k--) if (ch.extras[i][k] == attached) array_delete(ch.extras[i], k, 1);
        if (array_length(ch.extras[i]) == 0) ch.extras[i] = undefined;
    }
}

/// Stops everything that swings and starts it again from the animated pose: after moving a character to another place at once.
function skelplayer_physics_reset(ch) {
    if (!__skelplayer_is_ch(ch)) return;
    for (var i = 0; i < array_length(ch.sims); i++) ch.sims[i][0] = 0;
    ch.seen_x = ch.x;
    ch.seen_y = ch.y;
}

// ---- shapes -------------------------------------------------------------------------------------

/// Name of the hit area at a place in the room, or "". With `slot`, only that slot's area counts.
function skelplayer_hit_point(ch, xx, yy, slot = undefined) {
    return __skelplayer_hit(ch, slot, function(p, a) { return __skelplayer_inside(p, a[0], a[1]); }, [xx, yy]);
}

/// Name of the hit area that a line from (x1, y1) to (x2, y2) touches, or "": for fast shots.
function skelplayer_hit_line(ch, x1, y1, x2, y2, slot = undefined) {
    return __skelplayer_hit(ch, slot, function(p, a) {
        var n = array_length(p);
        if (__skelplayer_inside(p, a[0], a[1])) return true;
        for (var i = 0; i < n; i += 2) {
            var k = (i + 2) mod n;
            if (__skelplayer_lines_cross(a[0], a[1], a[2], a[3], p[i], p[i + 1], p[k], p[k + 1])) return true;
        }
        return false;
    }, [x1, y1, x2, y2]);
}

/// Name of the hit area that a circle touches, or "".
function skelplayer_hit_circle(ch, xx, yy, radius, slot = undefined) {
    return __skelplayer_hit(ch, slot, function(p, a) {
        var n = array_length(p);
        if (__skelplayer_inside(p, a[0], a[1])) return true;
        for (var i = 0; i < n; i += 2) {
            var k = (i + 2) mod n, dx = p[k] - p[i], dy = p[k + 1] - p[i + 1], d = dx * dx + dy * dy;
            var t = d > 0 ? clamp(((a[0] - p[i]) * dx + (a[1] - p[i + 1]) * dy) / d, 0, 1) : 0;
            if (point_distance(a[0], a[1], p[i] + dx * t, p[i + 1] + dy * t) <= a[2]) return true;
        }
        return false;
    }, [xx, yy, radius]);
}

/// Corners of the hit area, path or mask that a slot shows, in the room: [x, y, x, y, ...], or undefined.
function skelplayer_get_shape(ch, slot) {
    var s = __skelplayer_slot_of(ch, slot);
    if (s < 0) return undefined;
    var att = __skelplayer_shown(ch, s);
    if (att == undefined || (att.kind != __SKP_BOX && att.kind != __SKP_PATH && att.kind != __SKP_CLIP)) return undefined;
    var out = [];
    __skelplayer_vertices(ch, s, att, out, __skelplayer_room(ch));
    return out;
}

/// Whether the drawing in a slot covers a place in the room (the shape of its mesh or the rectangle of its picture, not its pixels).
function skelplayer_point_in_slot(ch, slot, xx, yy) {
    var s = __skelplayer_slot_of(ch, slot);
    if (s < 0) return false;
    var att = __skelplayer_shown(ch, s);
    if (att == undefined || att.kind > __SKP_MESH) return false;
    var v = [], t = att.tris, i, a, b, c;
    __skelplayer_vertices(ch, s, att, v, __skelplayer_room(ch));
    for (i = 0; i < array_length(t); i += 3) {
        a = t[i] * 2;
        b = t[i + 1] * 2;
        c = t[i + 2] * 2;
        if (point_in_triangle(xx, yy, v[a], v[a + 1], v[b], v[b + 1], v[c], v[c + 1])) return true;
    }
    return false;
}

/// Name of the topmost slot whose drawing covers a place in the room, or "".
function skelplayer_slot_at(ch, xx, yy) {
    if (!__skelplayer_is_ch(ch)) return "";
    for (var i = array_length(ch.order) - 1; i >= 0; i--) {
        var n = ch.skeleton.slot_names[ch.order[i]];
        if (skelplayer_point_in_slot(ch, n, xx, yy)) return n;
    }
    return "";
}

/// The rectangle around everything that is drawn: { left, top, right, bottom }, or undefined when nothing is.
function skelplayer_get_bounds(ch) {
    if (!__skelplayer_is_ch(ch)) return undefined;
    var m = __skelplayer_room(ch), i, k, att, v = [], l = infinity, t = infinity, r = -infinity, b = -infinity;
    for (i = 0; i < ch.skeleton.slot_count; i++) {
        att = __skelplayer_shown(ch, i);
        if (att == undefined || att.kind > __SKP_MESH) continue;
        __skelplayer_vertices(ch, i, att, v, m);
        for (k = 0; k < att.count * 2; k += 2) {
            l = min(l, v[k]);
            r = max(r, v[k]);
            t = min(t, v[k + 1]);
            b = max(b, v[k + 1]);
        }
    }
    return is_infinity(l) ? undefined : { left: l, top: t, right: r, bottom: b };
}

// ---- private: files and pictures ------------------------------------------------------------------

function __skelplayer_is_sk(sk) {
    return is_struct(sk) && is_instanceof(sk, SkelPlayerSkeleton) && !sk.freed;
}

function __skelplayer_is_ch(ch) {
    return is_struct(ch) && is_instanceof(ch, SkelPlayerCharacter) && ch.skeleton != undefined && !ch.skeleton.freed;
}

function __skelplayer_copy(a) {
    var out = [];
    array_copy(out, 0, a, 0, array_length(a));
    return out;
}

function __skelplayer_no(ch, text) {
    __skelplayer_global().error = text;
    return false;
}

function __skelplayer_buffer_text(b) {
    var size = buffer_get_size(b), keep = buffer_tell(b), start = 0;
    if (size >= 3 && buffer_peek(b, 0, buffer_u8) == 239 && buffer_peek(b, 1, buffer_u8) == 187 && buffer_peek(b, 2, buffer_u8) == 191) start = 3;
    // A copy with room for the closing zero, so the text can't run on past the end.
    var c = buffer_create(size - start + 1, buffer_fixed, 1);
    buffer_seek(c, buffer_seek_start, 0);
    if (size > start) buffer_copy(b, start, size - start, c, 0);
    buffer_poke(c, size - start, buffer_u8, 0);
    buffer_seek(c, buffer_seek_start, 0);
    var t = buffer_read(c, buffer_string);
    buffer_delete(c);
    buffer_seek(b, buffer_seek_start, keep);
    return t;
}

function __skelplayer_file(file) {
    var g = __skelplayer_global();
    g.error = "";
    if (!is_string(file) || !file_exists(file)) {
        g.error = "there is no file '" + string(file) + "'";
        return undefined;
    }
    var b = buffer_load(file);
    if (b < 0) {
        g.error = "the file '" + file + "' can't be read";
        return undefined;
    }
    var t = __skelplayer_buffer_text(b);
    buffer_delete(b);
    return t;
}

/// In browsers json_parse hides fields with the name of a built-in variable (speed, layer, depth...). This stores them again.
function __skelplayer_repair(v) {
    var i, n;
    if (is_array(v)) {
        n = array_length(v);
        if (n > 0 && is_numeric(v[0])) return;
        for (i = 0; i < n; i++) if (!is_numeric(v[i])) __skelplayer_repair(v[i]);
        return;
    }
    if (!is_struct(v)) return;
    var names = struct_get_names(v);
    n = array_length(names);
    for (i = 0; i < n; i++) {
        var f = v[$ names[i]];
        if (f == undefined) {
            var search = { wanted: names[i], found: undefined };
            struct_foreach(v, method(search, function(_n, _v) { if (_n == wanted) found = _v; }));
            f = search.found;
            if (f != undefined) {
                struct_remove(v, names[i]);
                v[$ names[i]] = f;
            }
        }
        if (!is_numeric(f)) __skelplayer_repair(f);
    }
}

function __skelplayer_parse(json) {
    var g = __skelplayer_global(), root = undefined, sk = undefined;
    g.error = "";
    g.warnings = [];
    if (!is_string(json) || string_length(json) < 2) {
        g.error = "the file is empty";
        return undefined;
    }
    try {
        root = json_parse(json);
    }
    catch (e) {
        g.error = "not valid JSON (damaged or cut off?)";
        return undefined;
    }
    if (!is_struct(root)) {
        g.error = "not a skeleton JSON file";
        return undefined;
    }
    try {
        if (os_browser != browser_not_a_browser) __skelplayer_repair(root);
        sk = __skelplayer_read(root, "");
    }
    catch (e) {
        g.error = is_struct(e) && struct_exists(e, "skelplayer") ? e.message : "damaged skeleton data: " + (is_struct(e) ? string(e.message) : string(e));
        return undefined;
    }
    return sk;
}

/// Name of a picture of a sequence.
function __skelplayer_frame_name(att, i) {
    if (att.sequence == undefined) return att.image;
    var n = string(att.sequence.start + i);
    while (string_length(n) < att.sequence.digits) n = "0" + n;
    return att.image + n;
}

function __skelplayer_image_names(sk) {
    var seen = {}, out = [], i, k, att, n;
    for (i = 0; i < array_length(sk.atts); i++) {
        att = sk.atts[i];
        if (att.kind > __SKP_MESH) continue;
        for (k = 0; k < (att.sequence == undefined ? 1 : att.sequence.count); k++) {
            n = __skelplayer_frame_name(att, k);
            if (seen[$ "k:" + n] == undefined) array_push(out, n);
            seen[$ "k:" + n] = true;
        }
    }
    return out;
}

function __skelplayer_add_sprite(sk, file) {
    var s = sprite_add(file, 1, false, false, 0, 0);
    if (s >= 0) array_push(sk.own, s);
    return s;
}

function __skelplayer_numbers(text) {
    var parts = string_split(text, ","), out = [];
    for (var i = 0; i < array_length(parts); i++) {
        var t = string_trim(parts[i]), v = 0;
        try { v = real(t); } catch (e) { __skelplayer_fail("the atlas has '" + t + "' where a number belongs"); }
        array_push(out, v);
    }
    while (array_length(out) < 4) array_push(out, 0);
    return out;
}

/// Reads an atlas and connects its pages.
function __skelplayer_use_atlas(sk, text, pages) {
    if (!is_string(text) || string_trim(text) == "") __skelplayer_fail("the atlas is empty");
    var lines = string_split(string_replace_all(text, "\r", ""), "\n"), i, page = undefined, r = undefined, list = [], files = [], line, c, key, v;
    for (i = 0; i < array_length(lines); i++) {
        line = string_trim(lines[i]);
        if (line == "") {
            page = undefined;
            r = undefined;
            continue;
        }
        c = string_pos(":", line);
        if (c == 0) {
            if (page == undefined) {
                page = { sprite: -1, width: 0, height: 0, pma: false, filter: false, uvs: undefined, texture: -1 };
                array_push(sk.pages, page);
                array_push(files, line);
            }
            else {
                r = { name: line, number: -1, page: array_length(sk.pages) - 1, x: 0, y: 0, w: 0, h: 0, left: 0, under: 0, ow: -1, oh: -1, turn: 0, dx: 0, dy: 0, whole: false };
                array_push(list, r);
            }
            continue;
        }
        if (page == undefined) __skelplayer_fail("not an atlas file");
        key = string_trim(string_copy(line, 1, c - 1));
        v = string_trim(string_delete(line, 1, c));
        if (r == undefined) {
            if (key == "size") {
                v = __skelplayer_numbers(v);
                page.width = v[0];
                page.height = v[1];
            }
            else if (key == "pma") page.pma = v == "true";
            else if (key == "filter") page.filter = string_pos("Nearest", v) != 1;
            continue;
        }
        switch (key) {
            case "bounds": v = __skelplayer_numbers(v); r.x = v[0]; r.y = v[1]; r.w = v[2]; r.h = v[3]; break;
            case "offsets": v = __skelplayer_numbers(v); r.left = v[0]; r.under = v[1]; r.ow = v[2]; r.oh = v[3]; break;
            case "xy": v = __skelplayer_numbers(v); r.x = v[0]; r.y = v[1]; break;
            case "size": v = __skelplayer_numbers(v); r.w = v[0]; r.h = v[1]; break;
            case "orig": v = __skelplayer_numbers(v); r.ow = v[0]; r.oh = v[1]; break;
            case "offset": v = __skelplayer_numbers(v); r.left = v[0]; r.under = v[1]; break;
            case "rotate": r.turn = v == "true" ? 90 : (v == "false" ? 0 : __skelplayer_numbers(v)[0]); break;
            case "index": r.number = __skelplayer_numbers(v)[0]; break;
        }
    }
    if (array_length(sk.pages) == 0) __skelplayer_fail("the atlas has no pages");
    for (i = 0; i < array_length(list); i++) {
        r = list[i];
        if (r.ow < 0) r.ow = r.w;
        if (r.oh < 0) r.oh = r.h;
        r.dx = r.left;
        r.dy = r.oh - r.h - r.under;
        sk.images[$ "k:" + r.name + (r.number >= 0 ? string(r.number) : "")] = r;
    }
    for (i = 0; i < array_length(sk.pages); i++) {
        page = sk.pages[i];
        if (is_string(pages)) {
            if (!file_exists(pages + files[i])) __skelplayer_fail("there is no picture '" + pages + files[i] + "'");
            page.sprite = __skelplayer_add_sprite(sk, pages + files[i]);
        }
        else page.sprite = is_array(pages) ? (i < array_length(pages) ? pages[i] : -1) : pages;
        if (is_undefined(page.sprite) || !sprite_exists(page.sprite)) __skelplayer_fail("there is no picture for page " + string(i + 1) + " ('" + files[i] + "')");
    }
    return true;
}

/// Once the pages are there: works out the texture positions of every attachment. False while they are still loading.
function __skelplayer_textures(sk) {
    var i, k, j, p, att, names = {}, n, e;
    for (i = 0; i < array_length(sk.pages); i++) {
        p = sk.pages[i];
        if (!sprite_exists(p.sprite)) return false;
        if (sprite_get_width(p.sprite) < 1 || sprite_get_height(p.sprite) < 1) return false;
        if (os_browser != browser_not_a_browser && p.width > 1 && array_contains(sk.own, p.sprite) && sprite_get_width(p.sprite) != p.width) return false;
    }
    for (i = 0; i < array_length(sk.pages); i++) {
        p = sk.pages[i];
        p.texture = sprite_get_texture(p.sprite, 0);
        if (p.width <= 0) p.width = sprite_get_width(p.sprite);
        if (p.height <= 0) p.height = sprite_get_height(p.sprite);
        // Where the page is on its texture: a sprite of the project may lie on a texture page, with its empty edges cut off.
        var u = sprite_get_uvs(p.sprite, 0), sw = sprite_get_width(p.sprite), sh = sprite_get_height(p.sprite);
        var kx = (u[2] - u[0]) / max(0.000001, u[6]), ky = (u[3] - u[1]) / max(0.000001, u[7]);
        p.uvs = [u[0] - u[4] / sw * kx, u[1] - u[5] / sh * ky, kx, ky];
    }
    for (i = 0; i < array_length(sk.atts); i++) {
        att = sk.atts[i];
        if (att.kind > __SKP_MESH) continue;
        att.frames = [];
        for (k = 0; k < (att.sequence == undefined ? 1 : att.sequence.count); k++) {
            n = __skelplayer_frame_name(att, k);
            e = sk.images[$ "k:" + n];
            if (e == undefined) {
                if (names[$ "k:" + n] == undefined) array_push(sk.warnings, "the picture '" + n + "' is not in the atlas, so " + att.label + " is not shown");
                names[$ "k:" + n] = true;
                array_push(att.frames, undefined);
                continue;
            }
            array_push(att.frames, __skelplayer_frame_make(sk, att, e));
        }
    }
    sk.textures_done = true;
    return true;
}

/// Texture positions of one attachment for one picture: [page, vertices or undefined, texture positions].
function __skelplayer_frame_make(sk, att, e) {
    var p = sk.pages[e.page], uv = att.uvs, verts = undefined, out = [], i, ow = max(1, e.ow), oh = max(1, e.oh), w = e.w, h = e.h;
    if (att.kind == __SKP_REGION) {
        // Only the part of the picture that was packed.
        var u0 = e.dx / ow, v0 = e.dy / oh, u1 = (e.dx + w) / ow, v1 = (e.dy + h) / oh;
        uv = [u0, v0, u1, v0, u1, v1, u0, v1];
        verts = __skelplayer_region_corners(att, u0, v0, u1, v1);
    }
    var quarter = abs(e.turn) mod 180 == 90, cx = e.x + (quarter ? h : w) / 2, cy = e.y + (quarter ? w : h) / 2, c = cos(-e.turn * __SKP_RAD), s = sin(-e.turn * __SKP_RAD);
    for (i = 0; i + 1 < array_length(uv); i += 2) {
        // A pixel of the packed picture. It stays inside, so neighbours on the page never show.
        var qx = clamp(uv[i] * ow - e.dx, 0, w) - w / 2, qy = clamp(uv[i + 1] * oh - e.dy, 0, h) - h / 2;
        array_push(out, p.uvs[0] + (cx + qx * c - qy * s) / p.width * p.uvs[2], p.uvs[1] + (cy + qx * s + qy * c) / p.height * p.uvs[3]);
    }
    return [e.page, verts, out];
}

// ---- private: playing -----------------------------------------------------------------------------

function __skelplayer_bone_of(ch, bone) {
    if (!__skelplayer_is_ch(ch)) return -1;
    var b = __skelplayer_find(ch.skeleton.bone_index, bone);
    if (b < 0) __skelplayer_no(ch, "there is no bone '" + string(bone) + "'");
    return b;
}

function __skelplayer_slot_of(ch, slot) {
    if (!__skelplayer_is_ch(ch)) return -1;
    var s = __skelplayer_find(ch.skeleton.slot_index, slot);
    if (s < 0) __skelplayer_no(ch, "there is no slot '" + string(slot) + "'");
    return s;
}

function __skelplayer_track(ch, track) {
    return __skelplayer_is_ch(ch) && is_numeric(track) && track >= 0 && track < array_length(ch.tracks) ? ch.tracks[track] : undefined;
}

function __skelplayer_entry(track, anim, name, loop, mix, delay) {
    return { track: track, anim: anim, name: name, loop: loop, mix: max(0, mix), mix_time: 0, delay: delay, time: 0, last: -1, fresh: true, alpha: 1, rate: 1, previous: undefined, queue: [],
        fade_in: false, once: -1, leaving: -1, leave_time: 0 };
}

function __skelplayer_note(ch, kind, e) {
    array_push(ch.notes, [kind, { name: e.name, track: e.track }]);
}

function __skelplayer_play(ch, name, loop, mix, track) {
    var i = __skelplayer_find(ch.skeleton.anim_index, name);
    if (i < 0 || !is_numeric(track) || track < 0 || track > 99) {
        __skelplayer_no(ch, i < 0 ? "there is no animation '" + string(name) + "'" : "a track is a number from 0 to 99");
        return undefined;
    }
    track = floor(track);
    while (array_length(ch.tracks) <= track) array_push(ch.tracks, undefined);
    var e = __skelplayer_entry(track, i, name, loop, mix, undefined), now = ch.tracks[track];
    if (now != undefined) {
        for (i = 0; i < array_length(now.queue); i++) __skelplayer_note(ch, "end", now.queue[i]);
        now.queue = [];
        __skelplayer_replace(ch, now, e);
    }
    else {
        e.fade_in = track > 0 && mix > 0;
        ch.tracks[track] = e;
        __skelplayer_note(ch, "start", e);
    }
    return e;
}

function __skelplayer_replace(ch, from, to) {
    if (from.previous != undefined) __skelplayer_note(ch, "end", from.previous);
    from.previous = undefined;
    to.previous = to.mix > 0 ? from : undefined;
    if (to.previous == undefined) __skelplayer_note(ch, "end", from);
    ch.tracks[to.track] = to;
    __skelplayer_note(ch, "start", to);
}

/// Moves the tracks on: starts what is queued and notes events.
function __skelplayer_advance(ch, dt) {
    var i, e, p, next, start;
    for (i = 0; i < array_length(ch.tracks); i++) {
        e = ch.tracks[i];
        if (e == undefined) continue;
        e.last = e.fresh ? -1 : e.time;
        e.fresh = false;
        e.time += dt * e.rate;
        e.mix_time += dt * e.rate;
        __skelplayer_events(ch, e);
        p = e.previous;
        if (p != undefined) {
            // What fades out keeps playing until the fade is over.
            p.last = p.time;
            p.time += dt * p.rate;
            __skelplayer_events(ch, p);
            if ((e.mix_time - e.mix) * __SKP_EXACT >= 0) {
                __skelplayer_note(ch, "end", p);
                e.previous = undefined;
            }
        }
        if (e.once >= 0 && e.leaving < 0 && e.time >= ch.skeleton.anims[e.anim].duration - e.once) {
            e.leaving = max(0, ch.skeleton.anims[e.anim].duration - e.time) + dt;
            e.leave_time = max(0.0001, e.leaving);
        }
        if (e.leaving >= 0) {
            e.leaving -= dt;
            if (e.leaving <= 0) {
                if (e.previous != undefined) __skelplayer_note(ch, "end", e.previous);
                __skelplayer_note(ch, "end", e);
                ch.tracks[i] = undefined;
                continue;
            }
        }
        if (array_length(e.queue)) {
            next = e.queue[0];
            start = next.delay ?? max(0, ch.skeleton.anims[e.anim].duration - next.mix);
            if ((e.time - start) * __SKP_EXACT >= 0) {
                array_delete(e.queue, 0, 1);
                next.queue = e.queue;
                e.queue = [];
                next.time = max(0, e.time - start);   // the time past the switch is not lost
                next.mix_time = next.time;
                next.last = -1;
                next.fresh = false;
                __skelplayer_replace(ch, e, next);
                __skelplayer_events(ch, next);
            }
        }
    }
}

/// Notes the events and ends that an entry passed in its last step.
function __skelplayer_events(ch, e) {
    var anim = ch.skeleton.anims[e.anim], d = anim.duration, from = e.last, to = e.time, loop, first, last;
    if (to < from) return;
    if (!e.loop || d <= 0) {
        __skelplayer_events_between(ch, e, anim, from, min(to, d), 0);
        if ((from - d) * __SKP_EXACT < 0 && (to - d) * __SKP_EXACT >= 0) __skelplayer_note(ch, "complete", e);
        return;
    }
    first = floor(max(from, 0) / d);
    last = floor(to / d);
    for (loop = first; loop <= last; loop++) {
        __skelplayer_events_between(ch, e, anim, loop == first ? from - loop * d : -1, loop == last ? to - loop * d : d, loop);
        if (loop < last) __skelplayer_note(ch, "complete", e);
    }
}

function __skelplayer_events_between(ch, e, anim, t0, t1, loop) {
    var n = array_length(anim.events), t = anim.event_times;
    for (var i = 0; i < n; i++) if ((t[i] - t0) * __SKP_EXACT > 0 && (t[i] - t1) * __SKP_EXACT <= 0) {
        var v = anim.events[i];
        array_push(ch.notes, ["event", { name: v.name, track: e.track, animation: e.name, time: v.time, int: v.int, float: v.float, text: v.text, audio: v.audio, volume: v.volume, balance: v.balance, loop: loop }]);
    }
}

function __skelplayer_apply_tracks(ch) {
    var i, e, a, d, sk = ch.skeleton;
    for (i = 0; i < array_length(ch.tracks); i++) {
        e = ch.tracks[i];
        if (e == undefined) continue;
        a = e.alpha;
        if (e.fade_in && e.mix_time < e.mix) a *= e.mix_time / e.mix;
        if (e.leaving >= 0) a *= clamp(e.leaving / e.leave_time, 0, 1);
        if (e.previous != undefined) {
            __skelplayer_apply_entry(ch, e.previous, (i == 0 ? 1 : a) * e.previous.alpha);
            a *= min(1, e.mix_time / e.mix);
        }
        __skelplayer_apply_entry(ch, e, a);
    }
}

function __skelplayer_apply_entry(ch, e, a) {
    if (a <= 0) return;
    var anim = ch.skeleton.anims[e.anim], d = anim.duration;
    __skelplayer_apply(ch, anim, e.loop && d > 0 ? __skelplayer_loop_time(e.time, d) : min(e.time, d), min(1, a), false, ch.loc);
}

/// After the animations: what the game set, then bones, constraints and everything that hangs on them.
function __skelplayer_finish(ch) {
    var i, f, k;
    for (i = 0; i < array_length(ch.forced); i++) ch.att[ch.forced[i][0]] = ch.forced[i][1];
    for (i = 0; i < array_length(ch.tints); i++) {
        f = ch.tints[i];
        for (k = 0; k < 4; k++) ch.col[f[0] * 4 + k] *= f[k + 1];
    }
    if (array_length(ch.sims)) {
        // Walking through the room swings the hair as well: the last place moves the other way in the character's own space.
        if (ch.x != ch.seen_x || ch.y != ch.seen_y) {
            __skelplayer_room_matrix(ch);
            var m = ch.room_m, det = m[0] * m[3] - m[1] * m[2], dx = ch.x - ch.seen_x, dy = ch.y - ch.seen_y;
            if (abs(det) * 1000000 > 1) {
                var sx = (m[3] * dx - m[2] * dy) / det, sy = (m[0] * dy - m[1] * dx) / det;
                for (i = 0; i < array_length(ch.sims); i++) if (ch.sims[i][0] != 0) {
                    f = ch.sims[i];
                    f[10] -= sx;
                    f[11] -= sy;
                    f[12] -= sx;
                    f[13] -= sy;
                }
            }
        }
        ch.seen_x = ch.x;
        ch.seen_y = ch.y;
    }
    __skelplayer_solve(ch, ch.physics_dt);
    ch.physics_dt = 0;
    if (array_length(ch.pinned)) __skelplayer_pin(ch);
}

/// Runs the callbacks for what was noted.
function __skelplayer_tell(ch) {
    var list = ch.notes;
    ch.notes = [];
    for (var i = 0; i < array_length(list); i++) {
        var f = ch.calls[$ "k:" + list[i][0]];
        if (f != undefined) f(ch, list[i][1]);
        if (ch.skeleton == undefined) return;   // destroyed by the callback
    }
}

// ---- private: bones moved by code -------------------------------------------------------------------

function __skelplayer_move(ch, bone) {
    var b = __skelplayer_bone_of(ch, bone), i;
    if (b < 0) return undefined;
    for (i = 0; i < array_length(ch.moves); i++) if (ch.moves[i].bone == b) return ch.moves[i];
    var m = { bone: b, place: undefined, direction: undefined, look: undefined, adjust: undefined };
    array_push(ch.moves, m);
    array_sort(ch.moves, function(a, b) { return a.bone - b.bone; });
    return m;
}

function __skelplayer_moves(ch) {
    __skelplayer_room_matrix(ch);
    var r = ch.room_m, det = r[0] * r[3] - r[1] * r[2], wm = ch.wm, app = ch.app, parent = ch.skeleton.bone_parent, i, m, o, w, p, xx, yy, dx, dy, d, mix, change;
    if (abs(det) * 1000000 * 1000000 < 1) return;
    for (i = 0; i < array_length(ch.moves); i++) {
        m = ch.moves[i];
        o = m.bone * 7;
        w = m.bone * 6;
        p = parent[m.bone] * 6;
        if (m.adjust != undefined) {
            app[o + 2] += m.adjust[0];
            app[o + 3] *= m.adjust[1];
            app[o + 4] *= m.adjust[2];
        }
        if (m.place != undefined) {
            // From the room into the skeleton, then into the parent bone.
            dx = m.place[0] - r[4];
            dy = m.place[1] - r[5];
            xx = (r[3] * dx - r[2] * dy) / det;
            yy = (r[0] * dy - r[1] * dx) / det;
            if (p >= 0) {
                d = wm[p] * wm[p + 3] - wm[p + 1] * wm[p + 2];
                if (abs(d) * 1000000 * 1000000 < 1) continue;
                dx = xx - wm[p + 4];
                dy = yy - wm[p + 5];
                xx = (wm[p + 3] * dx - wm[p + 2] * dy) / d;
                yy = (wm[p] * dy - wm[p + 1] * dx) / d;
            }
            app[o] += (xx - app[o]) * m.place[2];
            app[o + 1] += (yy - app[o + 1]) * m.place[2];
        }
        __skelplayer_branch(ch, m.bone);
        if (m.look == undefined && m.direction == undefined) continue;
        if (m.look != undefined) {
            dx = m.look[0] - (r[0] * wm[w + 4] + r[2] * wm[w + 5] + r[4]);
            dy = m.look[1] - (r[1] * wm[w + 4] + r[3] * wm[w + 5] + r[5]);
            mix = m.look[2];
            change = m.look[3];
            if (dx == 0 && dy == 0) continue;
        }
        else {
            dx = cos(m.direction[0] * __SKP_RAD);
            dy = -sin(m.direction[0] * __SKP_RAD);
            mix = m.direction[1];
            change = 0;
        }
        xx = (r[3] * dx - r[2] * dy) / det;
        yy = (r[0] * dy - r[1] * dx) / det;
        d = (arctan2(yy, xx) * __SKP_DEG) + change;
        if (p >= 0 && ch.inh[m.bone] == 0) {
            // Measured inside the parent: it may be stretched more one way than the other.
            var tx = cos(d * __SKP_RAD), ty = sin(d * __SKP_RAD);
            d = __skelplayer_turn((arctan2(wm[p] * ty - wm[p + 1] * tx, wm[p + 3] * tx - wm[p + 2] * ty) * __SKP_DEG)
                - (arctan2(wm[p] * wm[w + 1] - wm[p + 1] * wm[w], wm[p + 3] * wm[w] - wm[p + 2] * wm[w + 1]) * __SKP_DEG));
        }
        else {
            d = __skelplayer_turn(d - (arctan2(wm[w + 1], wm[w]) * __SKP_DEG));
            if (p >= 0 && wm[p] * wm[p + 3] - wm[p + 1] * wm[p + 2] < 0) d = -d;
        }
        app[o + 2] += d * mix;
        __skelplayer_branch(ch, m.bone);
    }
}

function __skelplayer_pin(ch) {
    var m = __skelplayer_room(ch), i, p, w;
    for (i = array_length(ch.pinned) - 1; i >= 0; i--) {
        p = ch.pinned[i];
        if (!instance_exists(p.who)) {
            array_delete(ch.pinned, i, 1);
            continue;
        }
        w = p.bone * 6;
        p.who.x = m[w] * p.along + m[w + 2] * p.side + m[w + 4];
        p.who.y = m[w + 1] * p.along + m[w + 3] * p.side + m[w + 5];
        if (p.turn) p.who.image_angle = point_direction(0, 0, m[w], m[w + 1]);
    }
}

// ---- private: the room ------------------------------------------------------------------------------

/// From the skeleton (Y up) to the room (Y down).
function __skelplayer_room_matrix(ch) {
    var k = ch.room_key, c, s;
    if (k[0] == ch.x && k[1] == ch.y && k[2] == ch.xscale && k[3] == ch.yscale && k[4] == ch.angle) return true;
    ch.room_key = [ch.x, ch.y, ch.xscale, ch.yscale, ch.angle];
    c = cos(ch.angle * __SKP_RAD);
    s = sin(ch.angle * __SKP_RAD);
    ch.room_m = [c * ch.xscale, -s * ch.xscale, -s * ch.yscale, -c * ch.yscale, ch.x, ch.y];
    return false;
}

/// The matrices of the bones in the room, worked out when first needed after a change.
function __skelplayer_room(ch) {
    if (__skelplayer_room_matrix(ch) && ch.room_ok) return ch.rm;
    var r = ch.room_m, a = r[0], b = r[1], c = r[2], d = r[3], xx = r[4], yy = r[5], wm = ch.wm, rm = ch.rm, n = ch.skeleton.bone_count * 6, i, p, q;
    for (i = 0; i < n; i += 2) {
        p = wm[i];
        q = wm[i + 1];
        rm[i] = a * p + c * q;
        rm[i + 1] = b * p + d * q;
        if (i mod 6 == 4) {
            rm[i] += xx;
            rm[i + 1] += yy;
        }
    }
    ch.room_ok = true;
    return rm;
}

// ---- private: shapes --------------------------------------------------------------------------------

function __skelplayer_hit(ch, slot, test, args) {
    if (!__skelplayer_is_ch(ch)) return "";
    var m = __skelplayer_room(ch), i, s, att, only = -1, p;
    if (slot != undefined) {
        only = __skelplayer_slot_of(ch, slot);
        if (only < 0) return "";
    }
    for (i = array_length(ch.order) - 1; i >= 0; i--) {
        s = ch.order[i];
        if (only >= 0 && s != only) continue;
        att = __skelplayer_shown(ch, s);
        if (att == undefined || att.kind != __SKP_BOX || att.count < 3) continue;
        p = [];
        __skelplayer_vertices(ch, s, att, p, m);
        if (test(p, args)) return att.name;
    }
    return "";
}

function __skelplayer_inside(p, xx, yy) {
    var n = array_length(p), inside = false, i, j = n - 2;
    for (i = 0; i < n; i += 2) {
        if ((p[i + 1] > yy) != (p[j + 1] > yy) && xx < (p[j] - p[i]) * (yy - p[i + 1]) / (p[j + 1] - p[i + 1]) + p[i]) inside = !inside;
        j = i;
    }
    return inside;
}

function __skelplayer_lines_cross(ax, ay, bx, by, cx, cy, dx, dy) {
    var d1 = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax), d2 = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax);
    var d3 = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx), d4 = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx);
    return d1 * d2 <= 0 && d3 * d4 <= 0 && !(d1 == 0 && d2 == 0);
}
