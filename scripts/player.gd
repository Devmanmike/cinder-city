extends CharacterBody3D
## The local player: souls-like melee on foot, and the driver when sitting in a car.
const Model = preload("res://scripts/model.gd")

const GRAV := 24.0
const SLEN := {"light": 0.55, "heavy": 0.95, "roll": 0.62, "flask": 1.1, "hurt": 0.42}
const COST := {"light": 16.0, "heavy": 30.0, "roll": 22.0, "flask": 0.0}

var main
var model: Node3D
var yaw := 0.0
var hp := 100.0
var max_hp := 100.0
var stamina := 100.0
var max_stamina := 100.0
var stam_delay := 0.0
var flasks := 4
var max_flasks := 4
var cash := 0
var dmg_mult := 1.0
var state := "idle"
var st := 0.0
var slen := 1.0
var hit_done := false
var queued := ""
var queue_t := 0.0
var invuln := false
var lock_target: Node3D = null
var car = null
var dead := false
var roll_dir := Vector3.FORWARD
var flask_used := false
var combo := 0
var move_speed := 0.0
var knock := Vector3.ZERO
var god := false
var resting := false

func setup(m, color: Color) -> void:
    main = m
    collision_layer = 2
    collision_mask = 1 | 4 | 8
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.38
    cap.height = 1.8
    cs.shape = cap
    cs.position.y = 0.9
    add_child(cs)
    model = Model.humanoid(color, Color(0.86, 0.72, 0.6), "sword", 1.0, true)
    add_child(model)
    floor_snap_length = 0.3

func fwd() -> Vector3:
    return Vector3(-sin(yaw), 0, -cos(yaw))

func _physics_process(delta: float) -> void:
    if main == null:
        return
    if car != null:
        _drive(delta)
        return
    st += delta
    invuln = false
    if stam_delay > 0.0:
        stam_delay -= delta
    elif state != "light" and state != "heavy" and state != "roll":
        var regen := 14.0 if state == "block" else 42.0
        stamina = minf(max_stamina, stamina + regen * delta)
    var inp: Vector2 = main.get_move_input() if main.can_control() else Vector2.ZERO
    var dir := Vector3(inp.x, 0, -inp.y).rotated(Vector3.UP, main.cam_yaw)
    var want := Vector3.ZERO
    if dead:
        Model.pose(model, "dead", st, 1.0, 0.0)
        _apply_move(Vector3.ZERO, delta)
        return
    if dir.length() > 0.2:
        resting = false
    for a in ["light", "heavy", "roll", "flask"]:
        if main.just(a):
            queued = a
            queue_t = 0.35
    if queue_t > 0.0:
        queue_t -= delta
        if queue_t <= 0.0:
            queued = ""
    if queued != "" and _can_start(queued):
        _start(queued, dir)
    var locked := lock_target != null and is_instance_valid(lock_target)
    match state:
        "idle", "run", "block":
            var blocking: bool = main.held("block") and stamina > 0.0
            var sprint: bool = main.sprinting() and not blocking and stamina > 1.0 and dir.length() > 0.2
            var spd := 4.4
            if blocking:
                spd = 1.9
            elif sprint:
                spd = 7.6
                stamina -= 13.0 * delta
                stam_delay = 0.35
            var ns := "run" if dir.length() > 0.1 else "idle"
            if blocking:
                ns = "block"
            if ns == "block" or state == "block":
                if ns != state:
                    st = 0.0
            state = ns
            want = dir * spd
            if locked and not sprint:
                _face_point(lock_target.global_position, delta, 14.0)
            elif dir.length() > 0.1:
                _face_dir(dir, delta, 12.0)
        "light", "heavy":
            var frac := st / slen
            var lunge_end := 0.35 if state == "light" else 0.55
            if frac < lunge_end:
                want = fwd() * (3.2 if state == "light" else 2.4)
            if locked and frac < 0.3:
                _face_point(lock_target.global_position, delta, 10.0)
            var hs := 0.32 if state == "light" else 0.5
            var he := 0.5 if state == "light" else 0.64
            if not hit_done and frac >= hs and frac <= he:
                hit_done = true
                if state == "light":
                    _do_hit(22.0, 2.3, false)
                else:
                    _do_hit(48.0, 2.8, true)
            if st >= slen:
                _end_action()
        "roll":
            var f := st / slen
            want = roll_dir * 8.6 * (1.0 - f * 0.65)
            invuln = st > 0.03 and st < 0.42
            if st >= slen:
                _end_action()
        "flask":
            want = dir * 1.4
            if not flask_used and st >= 0.6:
                flask_used = true
                hp = minf(max_hp, hp + max_hp * 0.45)
                main.on_flask()
            if st >= slen:
                _end_action()
        "hurt":
            want = knock
            knock = knock.move_toward(Vector3.ZERO, 18.0 * delta)
            if st >= slen:
                _end_action()
    _apply_move(want, delta)
    var ps := state
    var t := st
    if state == "idle" or state == "run" or state == "block":
        t = main.clock
    if resting and state == "idle":
        ps = "rest"
    Model.pose(model, ps, t, clampf(st / slen, 0.0, 1.0), move_speed, combo)

func _apply_move(want: Vector3, delta: float) -> void:
    var flat := Vector3(velocity.x, 0, velocity.z).move_toward(want, 45.0 * delta)
    if state == "roll" or state == "light" or state == "heavy" or state == "hurt":
        flat = want
    velocity.x = flat.x
    velocity.z = flat.z
    if is_on_floor():
        velocity.y = -1.0
    else:
        velocity.y -= GRAV * delta
    move_and_slide()
    move_speed = Vector3(velocity.x, 0, velocity.z).length()
    model.rotation.y = yaw
    if global_position.y < -10.0:
        global_position = main.fire_pos(main.last_fire)

func _face_dir(d: Vector3, delta: float, rate: float) -> void:
    var ty := atan2(-d.x, -d.z)
    yaw = lerp_angle(yaw, ty, clampf(rate * delta, 0.0, 1.0))

func _face_point(p: Vector3, delta: float, rate: float) -> void:
    var d := p - global_position
    d.y = 0
    if d.length() > 0.05:
        _face_dir(d, delta, rate)

func _can_start(a: String) -> bool:
    if main.player_busy():
        return false
    if a == "flask" and flasks <= 0:
        main.hud.toast("Out of flasks. Rest at a Cinder Fire.")
        queued = ""
        return false
    if a != "flask" and stamina <= 0.5:
        return false
    match state:
        "idle", "run", "block":
            return true
        "light":
            return st > slen * 0.62 and a != "flask"
        "heavy":
            return st > slen * 0.8 and a == "roll"
    return false

func _start(a: String, dir: Vector3) -> void:
    var prev := state
    state = a
    st = 0.0
    slen = SLEN[a]
    hit_done = false
    queued = ""
    queue_t = 0.0
    resting = false
    if a != "flask":
        stamina -= COST[a]
        stam_delay = 0.75
    var locked := lock_target != null and is_instance_valid(lock_target)
    match a:
        "light", "heavy":
            if a == "light":
                combo = (combo + 1) % 2 if prev == "light" else 0
            if locked:
                _face_point(lock_target.global_position, 1.0, 1.0)
            elif dir.length() > 0.1:
                _face_dir(dir, 1.0, 1.0)
            main.sfx("swing" if a == "light" else "swing_heavy", global_position)
        "roll":
            if dir.length() > 0.1:
                roll_dir = dir.normalized()
                _face_dir(roll_dir, 1.0, 1.0)
            else:
                roll_dir = -fwd()
                slen = 0.45
            main.sfx("roll", global_position)
        "flask":
            flasks -= 1
            flask_used = false

func _end_action() -> void:
    state = "idle"
    st = 0.0
    slen = 1.0

func _do_hit(dmg: float, reach: float, heavy: bool) -> void:
    var hits := 0
    for e in main.enemies:
        if not e.alive:
            continue
        var d: Vector3 = e.global_position - global_position
        d.y = 0
        var dist := d.length()
        var r: float = reach + e.radius
        if dist < r and (dist < e.radius + 0.8 or fwd().dot(d / maxf(dist, 0.001)) > 0.3):
            main.player_hit_enemy(e, dmg * dmg_mult, heavy)
            hits += 1
    if hits > 0:
        main.hitstop(0.08 if heavy else 0.045)

func take_damage(amount: float, from: Vector3, kb: float) -> String:
    if dead or car != null:
        return ""
    if invuln:
        main.hud.popup(global_position + Vector3(0, 2.1, 0), "dodged", Color(0.6, 0.85, 1.0))
        return "dodge"
    var to_src := from - global_position
    to_src.y = 0
    var dn := to_src.normalized() if to_src.length() > 0.01 else fwd()
    if state == "block" and fwd().dot(dn) > 0.15:
        stamina -= amount * 1.15
        stam_delay = 0.9
        main.sfx("block", global_position)
        if stamina <= 0.0:
            stamina = 0.0
            main.hud.toast("Guard broken!")
            _hurt(amount * 0.4, -dn * kb * 1.2, 0.9)
        else:
            velocity += -dn * kb * 0.6
            _hurt_chip(amount * 0.08)
        return "block"
    _hurt(amount, -dn * kb, 0.42)
    return "hit"

func _hurt_chip(amount: float) -> void:
    if god:
        return
    hp -= amount
    if hp <= 0.0:
        hp = 0.0
        _die()

func _hurt(amount: float, kbv: Vector3, len: float) -> void:
    if god:
        amount = 0.0
    hp -= amount
    main.on_player_hurt(amount)
    resting = false
    if hp <= 0.0:
        hp = 0.0
        _die()
        return
    state = "hurt"
    st = 0.0
    slen = len
    knock = kbv
    queued = ""

func _die() -> void:
    dead = true
    state = "dead"
    st = 0.0
    lock_target = null
    main.on_player_died(global_position)

func respawn(pos: Vector3) -> void:
    dead = false
    hp = max_hp
    stamina = max_stamina
    flasks = max_flasks
    state = "idle"
    st = 0.0
    slen = 1.0
    velocity = Vector3.ZERO
    global_position = pos
    resting = false

func enter_car(c) -> void:
    car = c
    c.driver_local = true
    model.visible = false
    collision_layer = 0
    collision_mask = 0
    state = "drive"
    lock_target = null
    resting = false
    main.sfx("door", global_position)

func exit_car() -> void:
    var c = car
    car = null
    c.driver_local = false
    var right := Vector3(cos(c.yaw), 0, -sin(c.yaw))
    global_position = c.global_position - right * 2.0 + Vector3(0, 0.3, 0)
    yaw = c.yaw
    model.visible = true
    collision_layer = 2
    collision_mask = 1 | 4 | 8
    state = "idle"
    st = 0.0
    velocity = Vector3.ZERO
    main.sfx("door", global_position)

func _drive(delta: float) -> void:
    var inp: Vector2 = main.get_move_input() if main.can_control() else Vector2.ZERO
    var throttle := inp.y + Input.get_action_strength("gas") - Input.get_action_strength("brake")
    car.drive(delta, clampf(throttle, -1.0, 1.0), clampf(inp.x, -1.0, 1.0), main.held("handbrake"))
    global_position = car.global_position
    yaw = car.yaw
    stamina = minf(max_stamina, stamina + 40.0 * delta)
