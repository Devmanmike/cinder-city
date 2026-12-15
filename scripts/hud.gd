extends CanvasLayer
## HUD: bars, compass, minimap, prompts, popups, boss bar, menus and touch controls.

var main
var draw_c: Control
var minimap: Control
var touch: Control
var menu: Control
var rest_panel: PanelContainer
var rest_label: Label
var name_edit: LineEdit
var code_edit: LineEdit
var status_lbl: Label
var font: Font
var toasts: Array = []
var big_text := ""
var big_col := Color.WHITE
var big_t := 0.0
var big_len := 3.0
var popups: Array = []
var hp_trail := 100.0
var hurt := 0.0
var last_dt := 0.016

func setup(m) -> void:
    main = m
    font = ThemeDB.fallback_font
    draw_c = Control.new()
    draw_c.set_anchors_preset(Control.PRESET_FULL_RECT)
    draw_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    draw_c.draw.connect(_draw_hud)
    add_child(draw_c)
    minimap = MiniMap.new()
    minimap.hud = self
    minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
    minimap.clip_contents = true
    if main.touch_mode:
        minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
        minimap.offset_left = -170
        minimap.offset_right = -14
        minimap.offset_top = 60
        minimap.offset_bottom = 216
    else:
        minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
        minimap.offset_left = -214
        minimap.offset_right = -18
        minimap.offset_top = -214
        minimap.offset_bottom = -18
    add_child(minimap)
    touch = TouchPad.new()
    touch.hud = self
    touch.set_anchors_preset(Control.PRESET_FULL_RECT)
    touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
    touch.visible = main.touch_mode
    add_child(touch)
    _build_rest()
    _build_menu()

func _label(text: String, size: int, col: Color) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", col)
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return l

func _button(text: String, cb: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.add_theme_font_size_override("font_size", 24)
    b.custom_minimum_size = Vector2(0, 52)
    b.pressed.connect(cb)
    return b

func _build_menu() -> void:
    menu = ColorRect.new()
    menu.color = Color(0.03, 0.02, 0.03, 0.72)
    menu.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(menu)
    var cc := CenterContainer.new()
    cc.set_anchors_preset(Control.PRESET_FULL_RECT)
    menu.add_child(cc)
    var v := VBoxContainer.new()
    v.custom_minimum_size = Vector2(520, 0)
    v.add_theme_constant_override("separation", 10)
    cc.add_child(v)
    v.add_child(_label("CINDER CITY", 72, Color(1.0, 0.58, 0.22)))
    v.add_child(_label("Souls-style sword fights in a burning open city. Steal cars, run jobs, fell the Kingpin. Bring friends.", 18, Color(0.85, 0.8, 0.75)))
    name_edit = LineEdit.new()
    name_edit.placeholder_text = "Your name"
    name_edit.text = "Ashen"
    name_edit.max_length = 16
    name_edit.add_theme_font_size_override("font_size", 22)
    v.add_child(name_edit)
    v.add_child(_button("Play solo", func(): main.start_solo()))
    v.add_child(_button("Host co-op room", func(): main.host_game()))
    var h := HBoxContainer.new()
    h.add_theme_constant_override("separation", 8)
    code_edit = LineEdit.new()
    code_edit.placeholder_text = "ROOM CODE"
    code_edit.max_length = 4
    code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    code_edit.add_theme_font_size_override("font_size", 24)
    h.add_child(code_edit)
    var jb := _button("Join", func(): main.join_game(code_edit.text))
    jb.custom_minimum_size = Vector2(140, 52)
    h.add_child(jb)
    v.add_child(h)
    status_lbl = _label("", 18, Color(1.0, 0.75, 0.4))
    v.add_child(status_lbl)
    var ctl := "Touch: left stick moves, drag right side to look, buttons on the right." if main.touch_mode else "WASD move · Mouse look · LMB attack · F heavy · RMB block · Space roll · Shift sprint · Q lock-on · R flask · E use/car"
    v.add_child(_label(ctl, 15, Color(0.7, 0.68, 0.66)))

func _build_rest() -> void:
    rest_panel = PanelContainer.new()
    rest_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
    rest_panel.offset_left = 30
    rest_panel.offset_top = -150
    rest_panel.offset_right = 410
    rest_panel.offset_bottom = 150
    var sb := StyleBoxFlat.new()
    sb.bg_color = Color(0.06, 0.04, 0.04, 0.88)
    sb.border_color = Color(1.0, 0.55, 0.2, 0.7)
    sb.set_border_width_all(2)
    sb.set_content_margin_all(14)
    rest_panel.add_theme_stylebox_override("panel", sb)
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 8)
    rest_panel.add_child(v)
    rest_label = _label("", 20, Color(1.0, 0.75, 0.45))
    v.add_child(rest_label)
    v.add_child(_button("[1] Vigor  +15 HP", func(): main.level_up("vig")))
    v.add_child(_button("[2] Endurance  +15 stamina", func(): main.level_up("end")))
    v.add_child(_button("[3] Strength  +12% damage", func(): main.level_up("str")))
    v.add_child(_button("Leave fire [E]", func(): main.close_rest()))
    rest_panel.visible = false
    add_child(rest_panel)

func show_menu(on: bool) -> void:
    menu.visible = on
    if on:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func show_rest(on: bool) -> void:
    rest_panel.visible = on
    if on:
        if not main.touch_mode:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        rest_label.text = "Rested. Enemies have returned.\nLevel up for $%d (you have $%d)" % [main.level_cost(), main.player.cash]

func set_status(s: String) -> void:
    status_lbl.text = s

func status_text() -> String:
    return status_lbl.text

func toast(s: String) -> void:
    toasts.append([s, 5.0])
    if toasts.size() > 5:
        toasts.pop_front()

func big(s: String, c: Color, len: float = 3.0) -> void:
    big_text = s
    big_col = c
    big_len = len
    big_t = len

func popup(p: Vector3, s: String, c: Color) -> void:
    popups.append({"p": p, "s": s, "c": c, "t": 0.0})
    if popups.size() > 30:
        popups.pop_front()

func _process(delta: float) -> void:
    last_dt = delta
    big_t = maxf(0.0, big_t - delta)
    hurt = maxf(0.0, hurt - delta * 1.6)
    for t in toasts:
        t[1] -= delta
    while not toasts.is_empty() and toasts[0][1] <= 0.0:
        toasts.pop_front()
    for p in popups:
        p.t += delta
    while not popups.is_empty() and popups[0].t > 1.1:
        popups.pop_front()
    draw_c.queue_redraw()
    minimap.visible = main.playing
    minimap.queue_redraw()
    if touch.visible:
        touch.queue_redraw()

func _t(pos: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
    draw_c.draw_string_outline(font, pos, s, align, width, size, 5, Color(0, 0, 0, 0.85 * col.a))
    draw_c.draw_string(font, pos, s, align, width, size, col)

func _bar(r: Rect2, frac: float, col: Color, trail: float = -1.0) -> void:
    draw_c.draw_rect(r.grow(2), Color(0, 0, 0, 0.65))
    draw_c.draw_rect(r, Color(0.08, 0.06, 0.06, 0.8))
    if trail >= 0.0:
        draw_c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(trail, 0, 1), r.size.y)), Color(0.95, 0.85, 0.6, 0.7))
    draw_c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y)), col)

func _draw_hud() -> void:
    var vs := draw_c.size
    if not main.playing:
        return
    var p = main.player
    var cam: Camera3D = main.camera
    if hurt > 0.0:
        draw_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.6, 0.0, 0.0, hurt * 0.28))
    # world-space markers
    for e in main.enemies:
        if not e.alive or e == main.boss:
            continue
        if e.hp >= e.max_hp and p.lock_target != e:
            continue
        var wp: Vector3 = e.top()
        if wp.distance_to(cam.global_position) > 26.0 or cam.is_position_behind(wp):
            continue
        var sp := cam.unproject_position(wp)
        _bar(Rect2(sp - Vector2(32, 0), Vector2(64, 6)), e.hp / e.max_hp, Color(0.8, 0.12, 0.1))
    var lt = p.lock_target
    if lt != null and is_instance_valid(lt):
        var lp: Vector3 = lt.chest()
        if not cam.is_position_behind(lp):
            var sp := cam.unproject_position(lp)
            draw_c.draw_arc(sp, 9.0, 0, TAU, 16, Color(1, 1, 1, 0.9), 2.0)
            draw_c.draw_circle(sp, 3.0, Color(1, 0.4, 0.2))
    if not main.job.is_empty():
        var tp: Vector3 = main.job.target + Vector3(0, 3.0, 0)
        if not cam.is_position_behind(tp):
            var sp := cam.unproject_position(tp)
            sp = sp.clamp(Vector2(30, 60), vs - Vector2(30, 60))
            var pts := PackedVector2Array([sp + Vector2(0, -12), sp + Vector2(9, 0), sp + Vector2(0, 12), sp + Vector2(-9, 0)])
            draw_c.draw_colored_polygon(pts, Color(1.0, 0.8, 0.25))
            var dist: float = Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(tp.x, tp.z))
            _t(sp + Vector2(-40, 30), "%dm" % int(dist), 16, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 80)
    if main.bag != null:
        var bp: Vector3 = main.bag.position + Vector3(0, 1.2, 0)
        if not cam.is_position_behind(bp):
            var sp := cam.unproject_position(bp)
            _t(sp + Vector2(-60, 0), "$%d" % main.bag_amount, 18, Color(0.45, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 120)
    for pu in popups:
        var wp: Vector3 = pu.p + Vector3(0, float(pu.t) * 1.2, 0)
        if cam.is_position_behind(wp):
            continue
        var sp := cam.unproject_position(wp)
        var c: Color = pu.c
        c.a = clampf(1.4 - float(pu.t) * 1.3, 0.0, 1.0)
        _t(sp - Vector2(50, 0), str(pu.s), 22, c, HORIZONTAL_ALIGNMENT_CENTER, 100)
    # player bars
    var x0 := 28.0
    var y0 := 26.0
    hp_trail = move_toward(hp_trail, p.hp, last_dt * 45.0)
    if hp_trail < p.hp:
        hp_trail = p.hp
    var hpw: float = 170.0 + p.max_hp * 1.4
    _bar(Rect2(x0, y0, hpw, 13), p.hp / p.max_hp, Color(0.72, 0.1, 0.08), hp_trail / p.max_hp)
    var stw: float = 150.0 + p.max_stamina * 1.2
    _bar(Rect2(x0, y0 + 21, stw, 9), p.stamina / p.max_stamina, Color(0.28, 0.62, 0.3))
    _t(Vector2(x0, y0 + 58), "Flasks %d/%d" % [p.flasks, p.max_flasks], 18, Color(1.0, 0.62, 0.3))
    var cash_s := "$ %d" % p.cash
    if main.touch_mode:
        _t(Vector2(vs.x - 330, 40), cash_s, 26, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 150)
    else:
        _t(Vector2(vs.x - 420, vs.y - 26), cash_s, 30, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 190)
    if main.player.car != null:
        _t(Vector2(x0, y0 + 84), "%d km/h" % int(absf(main.player.car.speed) * 3.6), 22, Color(0.7, 0.85, 1.0))
    # job
    var jt: String = main.job_text()
    if jt != "":
        _t(Vector2(x0, y0 + 112), jt, 18, Color(0.45, 0.95, 1.0))
    # compass
    _compass(vs)
    # room
    if main.online:
        _t(Vector2(vs.x - 420, 30), "ROOM %s  ·  %d player%s%s" % [main.room, main.puppets.size() + 1, "" if main.puppets.size() == 0 else "s", "  ·  host" if main.is_host() else ""], 18, Color(0.6, 0.9, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 400)
    # toasts
    var ty := vs.y * 0.42
    for t in toasts:
        var c := Color(0.95, 0.92, 0.88, clampf(float(t[1]), 0.0, 1.0))
        _t(Vector2(x0, ty), str(t[0]), 18, c)
        ty += 26.0
    # interact prompt
    if not main.interact.is_empty():
        var key := "E"
        if main.touch_mode:
            key = "USE"
        _t(Vector2(vs.x * 0.5 - 300, vs.y * 0.72), "[%s] %s" % [key, main.interact.text], 24, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, 600)
    # boss bar
    var b = main.boss
    if b.alive and p.global_position.distance_to(main.info.arena) < 28.0:
        var bw: float = minf(vs.x * 0.6, 760.0)
        var bx: float = (vs.x - bw) * 0.5
        var by: float = vs.y - 70.0
        if main.touch_mode:
            by = 70.0
        _t(Vector2(bx, by - 10), "Varga, the Ashen Kingpin" + ("  ·  ENRAGED" if b.phase == 2 else ""), 20, Color(1.0, 0.8, 0.6))
        _bar(Rect2(bx, by, bw, 12), b.hp / b.max_hp, Color(0.75, 0.12, 0.05) if b.phase == 1 else Color(1.0, 0.4, 0.05))
    # big centre text
    if big_t > 0.0:
        var a := clampf(big_t / 0.6, 0.0, 1.0) * clampf((big_len - big_t) / 0.3, 0.0, 1.0)
        var cy := vs.y * 0.42
        draw_c.draw_rect(Rect2(0, cy - 60, vs.x, 90), Color(0, 0, 0, 0.55 * a))
        var c := big_col
        c.a = a
        _t(Vector2(0, cy + 6), big_text, 54, c, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
    if not main.touch_mode and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not main.rest_menu:
        _t(Vector2(0, vs.y - 12), "Click the game to look around with the mouse", 15, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, vs.x)

func _compass(vs: Vector2) -> void:
    var w := 420.0
    var cx := vs.x * 0.5
    var y := 24.0
    draw_c.draw_rect(Rect2(cx - w * 0.5, y - 4, w, 26), Color(0, 0, 0, 0.45))
    var yaw: float = main.cam_yaw
    var marks := [["N", 0.0], ["NW", PI * 0.25], ["W", PI * 0.5], ["SW", PI * 0.75], ["S", PI], ["SE", -PI * 0.75], ["E", -PI * 0.5], ["NE", -PI * 0.25]]
    for mk in marks:
        var rel := wrapf(float(mk[1]) - yaw, -PI, PI)
        if absf(rel) > PI * 0.5:
            continue
        var x := cx - rel / (PI * 0.5) * (w * 0.5)
        var big_m: bool = str(mk[0]).length() == 1
        _t(Vector2(x - 20, y + 16), str(mk[0]), 18 if big_m else 13, Color(1, 1, 1, 0.95 if big_m else 0.6), HORIZONTAL_ALIGNMENT_CENTER, 40)
    var pts: Array = []
    if not main.job.is_empty():
        pts.append([main.job.target, Color(1.0, 0.8, 0.25)])
    if main.bag != null:
        pts.append([main.bag.position, Color(0.4, 1.0, 0.55)])
    pts.append([main.fire_nodes[main.last_fire].position, Color(1.0, 0.5, 0.2)])
    var pp: Vector3 = main.player.global_position
    for pt in pts:
        var d: Vector3 = pt[0] - pp
        if Vector2(d.x, d.z).length() < 2.0:
            continue
        var ay := atan2(-d.x, -d.z)
        var rel := wrapf(ay - yaw, -PI, PI)
        var x := cx - clampf(rel / (PI * 0.5), -1.0, 1.0) * (w * 0.5)
        draw_c.draw_circle(Vector2(x, y + 24), 5.0, pt[1])

class MiniMap extends Control:
    var hud

    func _w2m(w: Vector3, pp: Vector3, c: Vector2, s: float) -> Vector2:
        return c + Vector2(w.x - pp.x, w.z - pp.z) * s

    func _draw() -> void:
        var m = hud.main
        if not m.playing:
            return
        var sz := size
        var c := sz * 0.5
        var s := sz.x / 170.0
        var pp: Vector3 = m.player.global_position
        var pp2 := Vector2(pp.x, pp.z)
        draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.05, 0.07, 0.82))
        for r in m.info.roads:
            draw_rect(Rect2(c + (r.position - pp2) * s, r.size * s), Color(0.3, 0.29, 0.31))
        for r in m.info.buildings:
            draw_rect(Rect2(c + (r.position - pp2) * s, r.size * s), Color(0.15, 0.14, 0.17))
        draw_circle(_w2m(m.info.arena, pp, c, s), 18.5 * s, Color(0.4, 0.12, 0.06, 0.6))
        draw_rect(Rect2(_w2m(m.info.hideout, pp, c, s) - Vector2(18, 18) * s, Vector2(36, 36) * s), Color(0.4, 0.1, 0.08, 0.5), false, 2.0)
        for f in m.fire_nodes:
            draw_circle(_w2m(f.position, pp, c, s), 4.0, Color(1.0, 0.5, 0.15))
        draw_rect(Rect2(_w2m(m.info.job_board, pp, c, s) - Vector2(3, 3), Vector2(6, 6)), Color(0.3, 0.9, 1.0))
        for car in m.cars:
            var cp := _w2m(car.global_position, pp, c, s)
            draw_rect(Rect2(cp - Vector2(3, 3), Vector2(6, 6)), Color(0.45, 0.6, 1.0))
        for e in m.enemies:
            if not e.alive:
                continue
            var ep := _w2m(e.global_position, pp, c, s)
            draw_circle(ep, 5.0 if e == m.boss else 2.5, Color(1.0, 0.2, 0.15))
        for pu in m.puppets.values():
            draw_circle(_w2m(pu.global_position, pp, c, s), 4.0, Color(0.4, 0.95, 1.0))
        if m.bag != null:
            draw_circle(_w2m(m.bag.position, pp, c, s), 4.0, Color(0.4, 1.0, 0.55))
        if not m.job.is_empty():
            var jp := _w2m(m.job.target, pp, c, s)
            jp = jp.clamp(Vector2(6, 6), sz - Vector2(6, 6))
            draw_circle(jp, 6.0, Color(1.0, 0.8, 0.25))
        var y: float = m.player.yaw
        var f := Vector2(-sin(y), -cos(y))
        var r := Vector2(-f.y, f.x)
        draw_colored_polygon(PackedVector2Array([c + f * 9.0, c - f * 6.0 + r * 6.0, c - f * 6.0 - r * 6.0]), Color(1, 1, 1))
        draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.6, 0.3, 0.5), false, 2.0)
        draw_string(ThemeDB.fallback_font, Vector2(sz.x * 0.5 - 5, 14), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))

class TouchPad extends Control:
    var hud
    var stick_id := -1
    var stick_origin := Vector2.ZERO
    var stick_pos := Vector2.ZERO
    var look_id := -1
    var look_last := Vector2.ZERO
    var btn_touch := {}

    func buttons() -> Array:
        var s := size
        var bx := s.x - 95.0
        var by := s.y - 95.0
        var driving: bool = hud.main.player.car != null
        if driving:
            return [
                ["interact", "EXIT", Vector2(bx - 10, by - 150), 40.0],
                ["handbrake", "DRIFT", Vector2(bx, by), 56.0],
            ]
        return [
            ["light", "ATK", Vector2(bx, by), 56.0],
            ["heavy", "HEAVY", Vector2(bx - 128, by + 12), 42.0],
            ["roll", "ROLL", Vector2(bx - 18, by - 128), 44.0],
            ["block", "BLOCK", Vector2(bx - 138, by - 104), 40.0],
            ["flask", "FLASK", Vector2(bx - 250, by + 20), 36.0],
            ["interact", "USE", Vector2(bx - 255, by - 70), 36.0],
            ["lock", "LOCK", Vector2(bx + 20, by - 238), 34.0],
            ["sprint_toggle", "RUN", Vector2(bx - 112, by - 215), 34.0],
        ]

    func _input(ev: InputEvent) -> void:
        var m = hud.main
        if not visible or not m.playing:
            return
        if ev is InputEventScreenTouch:
            if ev.pressed:
                for b in buttons():
                    if ev.position.distance_to(b[2]) < float(b[3]) + 12.0:
                        var a: String = b[0]
                        if a == "sprint_toggle":
                            m.touch_sprint = not m.touch_sprint
                        else:
                            btn_touch[ev.index] = a
                            Input.action_press(a)
                        get_viewport().set_input_as_handled()
                        return
                if m.rest_menu and hud.rest_panel.get_global_rect().has_point(ev.position):
                    return
                if ev.position.x < size.x * 0.42:
                    stick_id = ev.index
                    stick_origin = ev.position
                    stick_pos = ev.position
                else:
                    look_id = ev.index
                    look_last = ev.position
            else:
                if btn_touch.has(ev.index):
                    Input.action_release(btn_touch[ev.index])
                    btn_touch.erase(ev.index)
                if ev.index == stick_id:
                    stick_id = -1
                    m.touch_move = Vector2.ZERO
                if ev.index == look_id:
                    look_id = -1
        elif ev is InputEventScreenDrag:
            if ev.index == stick_id:
                stick_pos = ev.position
                var d: Vector2 = (stick_pos - stick_origin) / 70.0
                d = d.limit_length(1.0)
                m.touch_move = Vector2(d.x, -d.y)
            elif ev.index == look_id:
                m.touch_look += ev.position - look_last
                look_last = ev.position

    func _draw() -> void:
        var m = hud.main
        if not m.playing:
            return
        var f := ThemeDB.fallback_font
        for b in buttons():
            var on: bool = Input.is_action_pressed(b[0]) if b[0] != "sprint_toggle" else m.touch_sprint
            draw_circle(b[2], b[3], Color(1, 1, 1, 0.32 if on else 0.14))
            draw_arc(b[2], b[3], 0, TAU, 28, Color(1.0, 0.7, 0.4, 0.6), 2.0)
            draw_string(f, b[2] + Vector2(-50, 7), b[1], HORIZONTAL_ALIGNMENT_CENTER, 100, 18, Color(1, 1, 1, 0.9))
        if stick_id >= 0:
            draw_circle(stick_origin, 70.0, Color(1, 1, 1, 0.1))
            draw_circle(stick_origin + (stick_pos - stick_origin).limit_length(70.0), 28.0, Color(1, 1, 1, 0.3))
        else:
            var home := Vector2(150, size.y - 150)
            draw_arc(home, 70.0, 0, TAU, 32, Color(1, 1, 1, 0.18), 2.0)
            draw_string(f, home + Vector2(-60, 6), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color(1, 1, 1, 0.35))
