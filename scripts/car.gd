extends CharacterBody3D
## Arcade car: throttle, brake/reverse, speed-scaled steering, handbrake drifts, crash slowdowns, runs enemies over.
const Model = preload("res://scripts/model.gd")

var main
var idx := 0
var yaw := 0.0
var speed := 0.0
var steer_vis := 0.0
var driver_local := false
var remote_driver := -1
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_speed := 0.0
var wheels: Array = []
var front: Array = []
var headlight: SpotLight3D
var body: Node3D
var hit_cd := {}
var spin := 0.0

func setup(m, i: int, pos: Vector3, y: float, color: Color) -> void:
    main = m
    idx = i
    yaw = y
    position = pos
    rotation.y = y
    collision_layer = 8
    collision_mask = 1 | 8
    var cs := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = Vector3(1.9, 1.1, 4.2)
    cs.shape = bs
    cs.position.y = 0.62
    add_child(cs)
    body = Node3D.new()
    add_child(body)
    var paint := Model.mat(color, 0.0, 0.3, 0.45)
    var parts: Array = [
        [Model.box(Vector3(1.95, 0.6, 4.3)), paint, Model.tf(Vector3(0, 0.66, 0))],
        [Model.box(Vector3(1.62, 0.56, 1.9)), paint, Model.tf(Vector3(0, 1.22, 0.35))],
        [Model.box(Vector3(1.7, 0.36, 2.0)), Model.mat(Color(0.04, 0.05, 0.08), 0.0, 0.1, 0.6), Model.tf(Vector3(0, 1.24, 0.35))],
    ]
    for s in [-1, 1]:
        parts.append([Model.box(Vector3(0.38, 0.16, 0.06)), Model.mat(Color(1.0, 0.95, 0.8), 3.0), Model.tf(Vector3(0.62 * s, 0.72, -2.16))])
        parts.append([Model.box(Vector3(0.4, 0.14, 0.06)), Model.mat(Color(1.0, 0.08, 0.05), 2.5), Model.tf(Vector3(0.62 * s, 0.76, 2.16))])
    Model.add_merged(body, parts)
    var tire := Model.mat(Color(0.05, 0.05, 0.05), 0.0, 0.9)
    var hub := Model.mat(Color(0.6, 0.6, 0.62), 0.0, 0.3, 0.8)
    var wheel_mesh := Model.merged([[Model.cyl(0.38, 0.38, 0.3, 10), tire, Model.tf(Vector3.ZERO, Vector3(0, 0, PI / 2))], [Model.box(Vector3(0.32, 0.5, 0.12)), hub, Model.tf(Vector3.ZERO)]])
    for x in [-1.0, 1.0]:
        for z in [-1.35, 1.35]:
            var piv := Node3D.new()
            piv.position = Vector3(x * 0.98, 0.38, z)
            body.add_child(piv)
            var spin_n := MeshInstance3D.new()
            spin_n.mesh = wheel_mesh
            piv.add_child(spin_n)
            wheels.append(spin_n)
            if z < 0.0:
                front.append(piv)
    headlight = SpotLight3D.new()
    headlight.position = Vector3(0, 0.85, -2.3)
    headlight.rotation.x = -0.12
    headlight.spot_range = 30.0
    headlight.spot_angle = 34.0
    headlight.light_energy = 3.0
    headlight.light_color = Color(1.0, 0.92, 0.75)
    headlight.visible = false
    add_child(headlight)
    net_pos = pos
    net_yaw = y

func occupied() -> bool:
    return driver_local or remote_driver >= 0

func fwd() -> Vector3:
    return Vector3(-sin(yaw), 0, -cos(yaw))

func drive(delta: float, throttle: float, steer: float, handbrake: bool) -> void:
    if throttle > 0.05:
        if speed < -0.5:
            speed = move_toward(speed, 0.0, 34.0 * delta * throttle)
        else:
            speed += 15.0 * throttle * delta * (1.0 - clampf(speed / 36.0, 0.0, 0.85))
    elif throttle < -0.05:
        if speed > 0.5:
            speed = move_toward(speed, 0.0, 34.0 * delta * -throttle)
        else:
            speed -= 9.0 * -throttle * delta
    else:
        speed = move_toward(speed, 0.0, 5.0 * delta)
    if handbrake:
        speed = move_toward(speed, 0.0, 10.0 * delta)
    speed = clampf(speed, -10.0, 32.0)
    var sf := clampf(speed / 6.0, -1.0, 1.0)
    var rate := 1.9 * (1.4 if handbrake else 1.0) * (1.0 - clampf(absf(speed) / 60.0, 0.0, 0.4))
    yaw -= steer * rate * sf * delta
    steer_vis = lerpf(steer_vis, steer, clampf(10.0 * delta, 0.0, 1.0))
    _integrate(delta, 1.8 if handbrake else 9.0)
    _run_over()
    headlight.visible = true

func _integrate(delta: float, grip: float) -> void:
    var want := fwd() * speed
    var flat := Vector3(velocity.x, 0, velocity.z).lerp(want, clampf(grip * delta, 0.0, 1.0))
    velocity.x = flat.x
    velocity.z = flat.z
    if is_on_floor():
        velocity.y = -2.0
    else:
        velocity.y -= 24.0 * delta
    var pre := flat.length()
    move_and_slide()
    for i in get_slide_collision_count():
        var c := get_slide_collision(i)
        var n := c.get_normal()
        if absf(n.y) < 0.5:
            var into := -n.dot(fwd() * signf(speed))
            if into > 0.25:
                if pre > 9.0 and driver_local:
                    main.on_crash(pre)
                speed *= 1.0 - into * 0.75
                break
    rotation.y = yaw
    _wheels(delta)

func _wheels(delta: float) -> void:
    spin += speed * delta / 0.38
    for w in wheels:
        w.rotation.x = -spin
    for f in front:
        f.rotation.y = -steer_vis * 0.45
    body.rotation.z = lerpf(body.rotation.z, -steer_vis * clampf(speed / 30.0, 0.0, 1.0) * 0.06, clampf(delta * 6.0, 0.0, 1.0))

func _run_over() -> void:
    if absf(speed) < 7.0:
        return
    var now := Time.get_ticks_msec()
    for e in main.enemies:
        if not e.alive:
            continue
        var d: Vector3 = e.global_position - global_position
        d.y = 0
        if d.length() < 2.3 + e.radius:
            if int(hit_cd.get(e.id, 0)) > now:
                continue
            hit_cd[e.id] = now + 700
            main.player_hit_enemy(e, absf(speed) * 3.2, true)
            main.sfx("crash", global_position)
            speed *= 0.8

func net_target(p: Vector3, y: float, s: float) -> void:
    net_pos = p
    net_yaw = y
    net_speed = s

func _physics_process(delta: float) -> void:
    if driver_local:
        return
    if remote_driver >= 0:
        if global_position.distance_to(net_pos) > 10.0:
            global_position = net_pos
        else:
            global_position = global_position.lerp(net_pos, clampf(delta * 10.0, 0.0, 1.0))
        yaw = lerp_angle(yaw, net_yaw, clampf(delta * 10.0, 0.0, 1.0))
        rotation.y = yaw
        speed = net_speed
        _wheels(delta)
        headlight.visible = true
        return
    headlight.visible = false
    if absf(speed) > 0.05 or not is_on_floor():
        speed = move_toward(speed, 0.0, 6.0 * delta)
        _integrate(delta, 9.0)
