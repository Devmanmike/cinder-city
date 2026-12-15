extends CharacterBody3D
## Thugs, brutes and the Kingpin boss. The host runs the AI; other players see a synced copy.
const Model = preload("res://scripts/model.gd")

const ATKS := {
    "thug": [
        {"pose": "light", "windup": 0.62, "active": 0.16, "recover": 0.75, "dmg": 15.0, "reach": 2.0, "lunge": 4.0, "cd": 1.1},
        {"pose": "heavy", "windup": 0.9, "active": 0.16, "recover": 0.9, "dmg": 24.0, "reach": 2.2, "lunge": 3.0, "cd": 1.4},
    ],
    "brute": [
        {"pose": "heavy", "windup": 1.05, "active": 0.18, "recover": 1.2, "dmg": 38.0, "reach": 2.9, "lunge": 2.5, "cd": 1.6},
        {"pose": "light", "windup": 0.8, "active": 0.2, "recover": 1.0, "dmg": 26.0, "reach": 3.0, "lunge": 3.0, "cd": 1.4},
    ],
    "boss": [
        {"pose": "light", "windup": 0.75, "active": 0.22, "recover": 0.8, "dmg": 26.0, "reach": 4.3, "lunge": 6.0, "cd": 0.9},
        {"pose": "heavy", "windup": 1.15, "active": 0.2, "recover": 1.1, "dmg": 42.0, "reach": 4.6, "lunge": 4.0, "cd": 1.2},
        {"pose": "heavy", "windup": 1.1, "active": 0.25, "recover": 1.3, "dmg": 34.0, "reach": 0.0, "aoe": 7.5, "lunge": 0.0, "cd": 1.4, "p2": true},
        {"pose": "light", "windup": 0.7, "active": 0.55, "recover": 1.0, "dmg": 30.0, "reach": 3.0, "lunge": 17.0, "cd": 1.2, "p2": true, "charge": true},
    ],
}

var main
var id := 0
var kind := "thug"
var tag := ""
var home := Vector3.ZERO
var hp := 70.0
var max_hp := 70.0
var speed := 3.6
var reward := 80
var radius := 0.45
var aggro := 13.0
var sc := 1.0
var alive := true
var authority := true
var state := "idle"
var st := 0.0
var yaw := 0.0
var atk: Dictionary = {}
var atk_idx := 0
var atk_hit_done := false
var cd := 0.0
var target: Node3D = null
var retarget := 0.0
var model: Node3D
var phase := 1
var poise := 0.0
var flash := 0.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var dead_t := 0.0
var ring: MeshInstance3D
var aura: OmniLight3D
var stagger_len := 0.5
var kb := Vector3.ZERO
var torso: MeshInstance3D
var wmeshes: Array = []
var wmats: Array = []
var move_speed := 0.0
var prev_pos := Vector3.ZERO
var engaged := false
var teleg := false

func setup(m, i: int, k: String, pos: Vector3, tg: String) -> void:
    main = m
    id = i
    kind = k
    tag = tg
    home = pos
    position = pos
    yaw = randf() * TAU
    var body := Color(0.2, 0.18, 0.17)
    var skin := Color(0.45, 0.4, 0.36)
    var weapon := "pipe"
    var eye := Color(1.0, 0.25, 0.1)
    match kind:
        "thug":
            hp = 70.0
            speed = 3.6
            reward = 80
            radius = 0.45
            body = [Color(0.22, 0.2, 0.2), Color(0.25, 0.14, 0.12), Color(0.15, 0.17, 0.22)][i % 3]
        "brute":
            hp = 200.0
            speed = 2.7
            reward = 220
            radius = 0.62
            sc = 1.35
            weapon = "hammer"
            body = Color(0.28, 0.2, 0.15)
        "boss":
            hp = 1100.0
            speed = 3.3
            reward = 3000
            radius = 1.05
            sc = 2.1
            aggro = 30.0
            weapon = "cleaver"
            body = Color(0.18, 0.1, 0.08)
            skin = Color(0.3, 0.22, 0.2)
            eye = Color(1.0, 0.6, 0.1)
    max_hp = hp
    collision_layer = 4
    collision_mask = 1 | 2 | 4 | 8
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = radius
    cap.height = maxf(1.8 * sc, radius * 2.0 + 0.1)
    cs.shape = cap
    cs.position.y = cap.height * 0.5
    add_child(cs)
    model = Model.humanoid(body, skin, weapon, sc, false, eye)
    add_child(model)
    torso = model.get_node("Rig/Torso")
    wmeshes = model.get_meta("wmeshes")
    for w in wmeshes:
        wmats.append(null)
    if kind == "boss":
        var head: Node3D = model.get_node("Rig/Head")
        for s in [-1, 1]:
            Model.add_mesh(head, Model.cyl(0.0, 0.07, 0.4, 5), Model.mat(Color(1.0, 0.5, 0.15), 3.0), Vector3(0.13 * s, 0.25, -0.02), Vector3(0, 0, -0.4 * s))
        Model.add_mesh(model.get_node("Rig"), Model.box(Vector3(0.9, 0.18, 0.5)), Model.mat(Color(0.5, 0.4, 0.2), 0.0, 0.3, 0.8), Vector3(0, 0.55, 0))
        ring = Model.add_mesh(self, Model.cyl(1.0, 1.0, 0.05, 24), Model.glow_mat(Color(1.0, 0.2, 0.05), 0.35), Vector3(0, 0.12, 0))
        ring.visible = false
        aura = OmniLight3D.new()
        aura.position = Vector3(0, 2.5, 0)
        aura.light_color = Color(1.0, 0.35, 0.1)
        aura.light_energy = 0.0
        aura.omni_range = 9.0
        add_child(aura)
    floor_snap_length = 0.3
    net_pos = pos
    prev_pos = pos

func fwd() -> Vector3:
    return Vector3(-sin(yaw), 0, -cos(yaw))

func chest() -> Vector3:
    return global_position + Vector3(0, 1.3 * sc, 0)

func top() -> Vector3:
    return global_position + Vector3(0, 2.15 * sc, 0)

func wmul() -> float:
    return 0.8 if phase == 2 else 1.0

func _set_state(s: String) -> void:
    state = s
    st = 0.0

func _physics_process(delta: float) -> void:
    if main == null:
        return
    st += delta
    flash = maxf(0.0, flash - delta * 5.0)
    torso.material_overlay = Model.get_flash() if flash > 0.0 else null
    if not alive:
        dead_t += delta
        Model.pose(model, "dead", dead_t, 1.0, 0.0)
        if dead_t > 2.5:
            visible = false
        return
    poise = maxf(0.0, poise - 14.0 * delta)
    if authority:
        _ai(delta)
    else:
        _puppet(delta)
    _timeline()
    move_speed = (global_position - prev_pos).length() / maxf(delta, 0.001)
    prev_pos = global_position
    model.rotation.y = yaw
    _pose()

func _pose() -> void:
    var ps := "idle"
    var fr := 0.0
    var t: float = main.clock + float(id)
    var tg := false
    if state == "windup" or state == "strike" or state == "recover":
        ps = str(atk.get("pose", "light"))
        var w := 0.45 if ps == "heavy" else 0.28
        var s := 0.62 if ps == "heavy" else 0.55
        if state == "windup":
            fr = w * clampf(st / (float(atk.windup) * wmul()), 0.0, 1.0)
            tg = true
            if kind != "thug":
                model.position.x = sin(st * 70.0) * 0.025
        elif state == "strike":
            fr = w + (s - w) * clampf(st / float(atk.active), 0.0, 1.0)
            model.position.x = 0.0
        else:
            fr = s + (1.0 - s) * clampf(st / float(atk.recover), 0.0, 1.0)
        t = st
    elif state == "stagger":
        ps = "hurt"
        fr = clampf(st / stagger_len, 0.0, 1.0)
        t = st
    elif move_speed > 0.4:
        ps = "run"
    Model.pose(model, ps, t, fr, move_speed)
    if tg != teleg:
        teleg = tg
        for k in wmeshes.size():
            wmeshes[k].material_override = Model.get_tele() if tg else wmats[k]
    if aura != null:
        aura.light_energy = (2.5 + sin(main.clock * 9.0) * 0.6) if phase == 2 else 0.0
    if ring != null:
        ring.visible = state == "windup" and atk.has("aoe")
        if ring.visible:
            var rr := float(atk.aoe) * clampf(st / (float(atk.windup) * wmul()), 0.15, 1.0) / sc
            ring.scale = Vector3(rr, 1.0, rr)

func _timeline() -> void:
    match state:
        "windup":
            if st >= float(atk.windup) * wmul():
                _set_state("strike")
                atk_hit_done = false
                main.sfx("enemy_swing" if not atk.has("aoe") else "slam", global_position)
                if atk.has("aoe"):
                    main.shake_at(global_position, 0.8)
        "strike":
            _check_hit()
            if st >= float(atk.active):
                _set_state("recover")
        "recover":
            if st >= float(atk.recover):
                _set_state("chase")
                cd = float(atk.cd) * (0.75 if phase == 2 else 1.0) * randf_range(0.8, 1.3)
        "stagger":
            if st >= stagger_len:
                _set_state("chase")

func _check_hit() -> void:
    if atk_hit_done:
        return
    var p = main.player
    if p.dead or p.car != null:
        return
    var d: Vector3 = p.global_position - global_position
    d.y = 0
    var dist := d.length()
    var hit := false
    if atk.has("aoe"):
        hit = dist < float(atk.aoe)
    else:
        hit = dist < float(atk.reach) + 0.45 and (dist < radius + 0.7 or fwd().dot(d / maxf(dist, 0.01)) > 0.25)
    if hit:
        atk_hit_done = true
        var dmg := float(atk.dmg) * (1.15 if phase == 2 else 1.0)
        p.take_damage(dmg, global_position, 6.0 if str(atk.pose) == "heavy" else 3.5)

func _choose(dist: float) -> int:
    var opts: Array = []
    var list: Array = ATKS[kind]
    for i in list.size():
        var a: Dictionary = list[i]
        if a.get("p2", false) and phase < 2:
            continue
        if a.has("aoe"):
            if dist < float(a.aoe) * 0.7:
                opts.append(i)
        elif a.get("charge", false):
            if dist > 6.0 and dist < 18.0:
                opts.append(i)
                opts.append(i)
        elif dist < float(a.reach) * 0.9:
            opts.append(i)
    if opts.is_empty():
        return -1
    return opts[randi() % opts.size()]

func _ai(delta: float) -> void:
    cd -= delta
    retarget -= delta
    var v := Vector3.ZERO
    match state:
        "idle", "chase":
            if retarget <= 0.0 or not main.target_valid(target):
                retarget = 0.4
                target = main.find_target(self)
            if target != null and kind != "boss" and global_position.distance_to(home) > 40.0:
                target = null
            if target != null:
                engaged = true
                state = "chase"
                var d := target.global_position - global_position
                d.y = 0
                var dist := d.length()
                _face(d, delta, 8.0)
                var pick := -1
                if cd <= 0.0:
                    pick = _choose(dist)
                if pick >= 0:
                    start_attack(pick, true)
                elif dist > radius + 1.2:
                    v = d.normalized() * speed * (1.3 if phase == 2 else 1.0)
            else:
                engaged = false
                state = "idle"
                var dh := home - global_position
                dh.y = 0
                if dh.length() > 1.5:
                    v = dh.normalized() * speed * 0.6
                    _face(dh, delta, 5.0)
        "windup":
            if target != null and main.target_valid(target) and st < float(atk.windup) * wmul() * 0.65:
                var d := target.global_position - global_position
                d.y = 0
                _face(d, delta, 5.0)
        "strike":
            v = fwd() * float(atk.lunge) * (1.0 - 0.5 * st / float(atk.active))
            if atk.get("charge", false) and target != null and main.target_valid(target):
                if target.global_position.distance_to(global_position) < radius + 1.0:
                    v *= 0.2
        "stagger":
            v = kb
            kb = kb.move_toward(Vector3.ZERO, 14.0 * delta)
    velocity.x = v.x
    velocity.z = v.z
    if is_on_floor():
        velocity.y = -1.0
    else:
        velocity.y -= 22.0 * delta
    move_and_slide()
    if kind == "boss":
        var off: Vector3 = global_position - main.info.arena
        off.y = 0
        if off.length() > 16.0:
            global_position -= off.normalized() * (off.length() - 16.0)

func _face(d: Vector3, delta: float, rate: float) -> void:
    if d.length() < 0.05:
        return
    yaw = lerp_angle(yaw, atan2(-d.x, -d.z), clampf(rate * delta, 0.0, 1.0))

func _puppet(delta: float) -> void:
    global_position = global_position.lerp(net_pos, clampf(delta * 10.0, 0.0, 1.0))
    if global_position.distance_to(net_pos) > 6.0:
        global_position = net_pos
    yaw = lerp_angle(yaw, net_yaw, clampf(delta * 10.0, 0.0, 1.0))

func start_attack(i: int, send: bool) -> void:
    var list: Array = ATKS[kind]
    if i < 0 or i >= list.size():
        return
    atk_idx = i
    atk = list[i]
    _set_state("windup")
    atk_hit_done = false
    if kind == "boss" and atk.has("aoe"):
        main.sfx("roar", global_position)
    if send and main.online:
        main.net.send({"t": "ea", "i": id, "k": i, "r": snappedf(yaw, 0.01)})

func take_hit(dmg: float, from: Vector3, heavy: bool, killer: int) -> void:
    if not alive:
        return
    hp -= dmg
    flash = 1.0
    engaged = true
    if kind == "boss" and phase == 1 and hp <= max_hp * 0.5 and hp > 0.0:
        phase = 2
        _set_state("stagger")
        stagger_len = 1.6
        kb = Vector3.ZERO
        main.on_boss_phase2()
        if main.online:
            main.net.send({"t": "p2"})
    poise += dmg * (1.6 if heavy else 1.0)
    var thresh := 25.0
    if kind == "brute":
        thresh = 65.0
    elif kind == "boss":
        thresh = 170.0
    if poise >= thresh and state != "stagger":
        poise = 0.0
        _set_state("stagger")
        stagger_len = 0.5 if kind == "thug" else 0.85
        var away := global_position - from
        away.y = 0
        kb = away.normalized() * (5.0 if heavy else 2.5)
    if target == null:
        target = main.find_target(self, 60.0)
    if hp <= 0.0:
        die(killer)

func die(killer: int) -> void:
    die_visual()
    main.on_enemy_killed(self, killer)

func die_visual() -> void:
    alive = false
    hp = 0.0
    _set_state("dead")
    dead_t = 0.0
    collision_layer = 0
    collision_mask = 1
    teleg = false
    for k in wmeshes.size():
        wmeshes[k].material_override = wmats[k]
    if ring != null:
        ring.visible = false

func respawn() -> void:
    alive = true
    hp = max_hp
    phase = 1
    poise = 0.0
    global_position = home
    net_pos = home
    prev_pos = home
    visible = true
    collision_layer = 4
    collision_mask = 1 | 2 | 4 | 8
    _set_state("idle")
    target = null
    engaged = false
    cd = 0.5

func remote_attack(i: int, r: float) -> void:
    if not alive:
        return
    yaw = r
    start_attack(i, false)

func net_row() -> Array:
    return [id, snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01), snappedf(yaw, 0.01), int(ceil(hp)), phase]

func apply_net(a: Array) -> void:
    var nhp := float(a[5])
    phase = int(a[6])
    if nhp > 0.0 and not alive:
        respawn()
        global_position = Vector3(float(a[1]), float(a[2]), float(a[3]))
    if nhp < hp - 0.5 and alive:
        flash = 1.0
    if nhp <= 0.0 and alive:
        die_visual()
    hp = nhp
    net_pos = Vector3(float(a[1]), float(a[2]), float(a[3]))
    net_yaw = float(a[4])
