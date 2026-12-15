extends Node3D
## Cinder City: game flow, camera, input, jobs, checkpoints, death drops and co-op sync.
const World = preload("res://scripts/world.gd")
const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const CarScript = preload("res://scripts/car.gd")
const PuppetScript = preload("res://scripts/puppet.gd")
const HudScript = preload("res://scripts/hud.gd")
const NetScript = preload("res://scripts/net.gd")
const SfxScript = preload("res://scripts/sfx.gd")

const RELAY_URL := "wss://cinder-city-relay.howstreamy.workers.dev/ws"
const COLORS := [Color(0.62, 0.33, 0.16), Color(0.2, 0.45, 0.72), Color(0.32, 0.6, 0.3), Color(0.6, 0.25, 0.55), Color(0.78, 0.66, 0.24), Color(0.28, 0.64, 0.66)]
const CAR_COLORS := [Color(0.55, 0.08, 0.08), Color(0.1, 0.25, 0.5), Color(0.75, 0.6, 0.1), Color(0.12, 0.12, 0.13), Color(0.85, 0.85, 0.85), Color(0.2, 0.45, 0.25), Color(0.5, 0.2, 0.55)]

var info: Dictionary
var player
var enemies: Array = []
var cars: Array = []
var boss = null
var hud
var net
var sfxn
var puppets := {}
var my_id := 1
var host_id := 1
var online := false
var room := ""
var playing := false
var touch_mode := false
var touch_sprint := false
var cam_rig: Node3D
var spring: SpringArm3D
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.28
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
var last_fire := 0
var bag: Node3D = null
var bag_amount := 0
var job := {}
var job_cycle := 0
var boss_defeated := false
var shake := 0.0
var send_t := 0.0
var snap_t := 0.0
var player_name := "Ashen"
var my_color: Color = COLORS[0]
var rest_menu := false
var levels := {"vig": 0, "end": 0, "str": 0}
var look_idle := 10.0
var capture_grace := 0.0
var respawn_t := -1.0
var fire_nodes: Array = []
var clock := 0.0
var auto := ""
var params := {}
var interact := {}
var _web_t := 0.0

func _ready() -> void:
    randomize()
    params = _read_params()
    touch_mode = _detect_touch()
    _setup_input()
    World.opts = params
    if params.has("nomsaa"):
        get_viewport().msaa_3d = Viewport.MSAA_DISABLED
    info = World.build(self)
    fire_nodes = info.fire_nodes
    sfxn = SfxScript.new()
    add_child(sfxn)
    sfxn.setup(self)
    player = PlayerScript.new()
    add_child(player)
    my_color = COLORS[randi() % COLORS.size()]
    player.setup(self, my_color)
    player.global_position = info.spawn
    player.yaw = 0.0
    var eid := 0
    for s in (info.spawns if not params.has("noe") else []):
        var e = EnemyScript.new()
        add_child(e)
        e.setup(self, eid, s.kind, s.pos, s.tag)
        enemies.append(e)
        eid += 1
    boss = EnemyScript.new()
    add_child(boss)
    boss.setup(self, eid, "boss", info.arena, "boss")
    boss.yaw = PI / 2
    enemies.append(boss)
    for i in info.cars.size():
        var c = CarScript.new()
        add_child(c)
        c.setup(self, i, info.cars[i].pos, info.cars[i].yaw, CAR_COLORS[i % CAR_COLORS.size()])
        cars.append(c)
    if not params.has("novr"):
        _apply_vis_ranges(self)
    _setup_camera()
    if not params.has("noash"):
        _ash()
    net = NetScript.new()
    add_child(net)
    net.message.connect(_on_net)
    net.closed.connect(_on_net_closed)
    hud = HudScript.new()
    add_child(hud)
    hud.setup(self)
    if params.has("name"):
        player_name = str(params.name).substr(0, 16)
        hud.name_edit.text = player_name
    if params.has("room"):
        hud.code_edit.text = str(params.room).to_upper()
    auto = str(params.get("auto", ""))
    if params.has("god"):
        player.god = true
    if params.has("testbox"):
        var tb := MeshInstance3D.new()
        tb.mesh = BoxMesh.new()
        var tm := StandardMaterial3D.new()
        tm.albedo_color = Color(0, 1, 0)
        tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        tb.material_override = tm
        tb.position = Vector3(0, 0, -3)
        camera.add_child(tb)
        print("vp disable_3d=", get_viewport().disable_3d, " size=", get_viewport().size, " cam=", camera.global_position, " far=", camera.far)
    if params.has("count"):
        var stats := {"mi": 0, "mats": {}, "meshes": {}, "lights": 0, "bodies": 0, "label": 0}
        _count(self, stats)
        print("MI=", stats.mi, " uniqueMats=", stats.mats.size(), " uniqueMeshes=", stats.meshes.size(), " lights=", stats.lights, " bodies=", stats.bodies, " labels=", stats.label)
    if params.has("hide"):
        for cls in str(params.hide).split(","):
            _hide_class(self, cls)
    hud.show_menu(true)
    if auto != "":
        _run_auto.call_deferred()
    if params.has("shot") and not OS.has_feature("web"):
        get_tree().create_timer(float(params.get("shotdelay", "3"))).timeout.connect(func():
            get_viewport().get_texture().get_image().save_png(str(params.shot))
            get_tree().quit())

## Cull small far-away meshes. Keeps draw calls low for phones and software GPUs.
func _apply_vis_ranges(n: Node) -> void:
    for c in n.get_children():
        _apply_vis_ranges(c)
    if n is MeshInstance3D:
        var mi := n as MeshInstance3D
        if mi.mesh == null:
            return
        var ext := mi.mesh.get_aabb().size * mi.global_transform.basis.get_scale()
        var big := maxf(ext.x, maxf(ext.y, ext.z))
        if big < 3.0:
            mi.visibility_range_end = 60.0
            mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if big < 0.5 else mi.cast_shadow
        elif big < 12.0:
            mi.visibility_range_end = 110.0

func _count(n: Node, s: Dictionary) -> void:
    for c in n.get_children():
        _count(c, s)
    if n is MeshInstance3D:
        s.mi += 1
        s.mats[n.material_override] = true
        s.meshes[n.mesh] = true
    elif n is Light3D:
        s.lights += 1
    elif n is PhysicsBody3D:
        s.bodies += 1
    elif n is Label3D:
        s.label += 1

func _hide_class(n: Node, cls: String) -> void:
    for c in n.get_children():
        _hide_class(c, cls)
    if n.is_class(cls) and n is Node3D:
        (n as Node3D).visible = false

func _read_params() -> Dictionary:
    var out := {}
    var q := ""
    if OS.has_feature("web"):
        q = str(JavaScriptBridge.eval("location.search", true))
    else:
        q = "&".join(OS.get_cmdline_user_args()).replace("--", "")
    q = q.trim_prefix("?")
    for part in q.split("&", false):
        var kv := part.split("=")
        out[kv[0].uri_decode()] = kv[1].uri_decode() if kv.size() > 1 else "1"
    return out

func _detect_touch() -> bool:
    if params.has("touch"):
        return str(params.touch) == "1"
    if OS.has_feature("web"):
        var r = JavaScriptBridge.eval("((('ontouchstart' in window) || navigator.maxTouchPoints > 0) && window.matchMedia('(pointer: coarse)').matches) ? 1 : 0", true)
        return int(r) == 1
    return OS.has_feature("mobile")

# ---------------------------------------------------------------- input
func _act(a: String) -> void:
    if not InputMap.has_action(a):
        InputMap.add_action(a, 0.25)

func _key(a: String, k: Key) -> void:
    _act(a)
    var e := InputEventKey.new()
    e.physical_keycode = k
    InputMap.action_add_event(a, e)

func _jb(a: String, b: JoyButton) -> void:
    _act(a)
    var e := InputEventJoypadButton.new()
    e.button_index = b
    InputMap.action_add_event(a, e)

func _ja(a: String, axis: JoyAxis, v: float) -> void:
    _act(a)
    var e := InputEventJoypadMotion.new()
    e.axis = axis
    e.axis_value = v
    InputMap.action_add_event(a, e)

func _mb(a: String, b: MouseButton) -> void:
    if touch_mode:
        _act(a)
        return
    _act(a)
    var e := InputEventMouseButton.new()
    e.button_index = b
    InputMap.action_add_event(a, e)

func _setup_input() -> void:
    _key("move_forward", KEY_W); _key("move_forward", KEY_UP); _ja("move_forward", JOY_AXIS_LEFT_Y, -1.0)
    _key("move_back", KEY_S); _key("move_back", KEY_DOWN); _ja("move_back", JOY_AXIS_LEFT_Y, 1.0)
    _key("move_left", KEY_A); _key("move_left", KEY_LEFT); _ja("move_left", JOY_AXIS_LEFT_X, -1.0)
    _key("move_right", KEY_D); _key("move_right", KEY_RIGHT); _ja("move_right", JOY_AXIS_LEFT_X, 1.0)
    _ja("look_left", JOY_AXIS_RIGHT_X, -1.0); _ja("look_right", JOY_AXIS_RIGHT_X, 1.0)
    _ja("look_up", JOY_AXIS_RIGHT_Y, -1.0); _ja("look_down", JOY_AXIS_RIGHT_Y, 1.0)
    _mb("light", MOUSE_BUTTON_LEFT); _key("light", KEY_J); _jb("light", JOY_BUTTON_RIGHT_SHOULDER)
    _key("heavy", KEY_F); _key("heavy", KEY_K); _ja("heavy", JOY_AXIS_TRIGGER_RIGHT, 1.0)
    _mb("block", MOUSE_BUTTON_RIGHT); _key("block", KEY_L); _jb("block", JOY_BUTTON_LEFT_SHOULDER)
    _key("roll", KEY_SPACE); _jb("roll", JOY_BUTTON_B)
    _key("handbrake", KEY_SPACE); _jb("handbrake", JOY_BUTTON_B)
    _key("sprint", KEY_SHIFT); _jb("sprint", JOY_BUTTON_A)
    _key("interact", KEY_E); _jb("interact", JOY_BUTTON_Y)
    _key("flask", KEY_R); _jb("flask", JOY_BUTTON_X)
    _key("lock", KEY_Q); _key("lock", KEY_TAB); _mb("lock", MOUSE_BUTTON_MIDDLE); _jb("lock", JOY_BUTTON_RIGHT_STICK)
    _ja("gas", JOY_AXIS_TRIGGER_RIGHT, 1.0)
    _ja("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
    _key("lvl1", KEY_1); _jb("lvl1", JOY_BUTTON_DPAD_LEFT)
    _key("lvl2", KEY_2); _jb("lvl2", JOY_BUTTON_DPAD_UP)
    _key("lvl3", KEY_3); _jb("lvl3", JOY_BUTTON_DPAD_RIGHT)

func get_move_input() -> Vector2:
    var v := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))
    v += touch_move
    return v.limit_length(1.0)

func can_control() -> bool:
    return playing

func player_busy() -> bool:
    return rest_menu or not playing

func just(a: String) -> bool:
    return playing and capture_grace <= 0.0 and Input.is_action_just_pressed(a)

func held(a: String) -> bool:
    return playing and Input.is_action_pressed(a)

func sprinting() -> bool:
    return held("sprint") or touch_sprint

func _unhandled_input(event: InputEvent) -> void:
    if not playing or touch_mode:
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var lock_on: bool = player.lock_target != null
        if not lock_on:
            cam_yaw -= event.relative.x * 0.0032
            cam_pitch -= event.relative.y * 0.0026
            look_idle = 0.0
    elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        capture_grace = 0.15
    elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---------------------------------------------------------------- setup helpers
func _setup_camera() -> void:
    cam_rig = Node3D.new()
    add_child(cam_rig)
    spring = SpringArm3D.new()
    spring.spring_length = 4.3
    spring.collision_mask = 1
    spring.margin = 0.25
    var sh := SphereShape3D.new()
    sh.radius = 0.25
    spring.shape = sh
    spring.position = Vector3(0.45, 0, 0)
    cam_rig.add_child(spring)
    camera = Camera3D.new()
    camera.fov = 70.0
    camera.far = 320.0
    camera.near = 0.08 if not params.has("near") else 0.3
    spring.add_child(camera)
    camera.make_current()
    cam_rig.global_position = player.global_position + Vector3(0, 1.6, 0)

func _ash() -> void:
    var p := CPUParticles3D.new()
    p.amount = 90
    p.lifetime = 7.0
    p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    p.emission_box_extents = Vector3(22, 6, 22)
    p.direction = Vector3(0.3, 1, 0.1)
    p.spread = 40.0
    p.gravity = Vector3(0.2, 0.15, 0)
    p.initial_velocity_min = 0.2
    p.initial_velocity_max = 0.8
    var q := QuadMesh.new()
    q.size = Vector2(0.06, 0.06)
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(1.0, 0.55, 0.2)
    m.emission_enabled = true
    m.emission = Color(1.0, 0.45, 0.1)
    m.emission_energy_multiplier = 3.0
    m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    q.material = m
    p.mesh = q
    cam_rig.add_child(p)

func fire_pos(i: int) -> Vector3:
    return fire_nodes[i].position + Vector3(0, 0.1, 2.4)

func is_host() -> bool:
    return (not online) or my_id == host_id

func _set_authority() -> void:
    for e in enemies:
        e.authority = is_host()

# ---------------------------------------------------------------- game flow
func start_solo() -> void:
    net.close()
    online = false
    my_id = 1
    host_id = 1
    _set_authority()
    _begin()

func host_game() -> void:
    player_name = _clean_name(hud.name_edit.text)
    hud.set_status("Opening a room...")
    net.connect_to(RELAY_URL + "?mode=create&name=" + player_name.uri_encode())

func join_game(code: String) -> void:
    player_name = _clean_name(hud.name_edit.text)
    code = code.strip_edges().to_upper()
    if code.length() != 4:
        hud.set_status("Enter the 4-letter room code.")
        return
    hud.set_status("Joining room %s..." % code)
    net.connect_to(RELAY_URL + "?mode=join&room=" + code + "&name=" + player_name.uri_encode())

func _clean_name(s: String) -> String:
    s = s.strip_edges().substr(0, 16)
    return s if s != "" else "Ashen"

func _begin() -> void:
    player_name = _clean_name(hud.name_edit.text)
    playing = true
    hud.show_menu(false)
    if not touch_mode:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        capture_grace = 0.2
    hud.big("CINDER CITY", Color(1.0, 0.6, 0.25), 3.0)
    hud.toast("Rest at a Cinder Fire to heal and level up.")
    hud.toast("Check the glowing JOBS board for work.")

func _process(delta: float) -> void:
    clock += delta
    capture_grace = maxf(0.0, capture_grace - delta)
    _animate_fires()
    if not playing:
        cam_yaw += delta * 0.07
        _update_camera(delta)
        return
    _handle_look(delta)
    _handle_interact()
    _handle_rest_menu()
    _update_jobs(delta)
    _update_bag()
    _update_lock()
    _net_tick(delta)
    if respawn_t > 0.0:
        respawn_t -= delta
        if respawn_t <= 0.0:
            _respawn()
    _update_camera(delta)
    shake = maxf(0.0, shake - delta * 2.5)
    if params.has("debug"):
        _debug(delta)

var _dbg_t := 0.0
func _debug(delta: float) -> void:
    _dbg_t += delta
    if params.has("bot"):
        var near = find_nearest_enemy()
        if near != null and near.global_position.distance_to(player.global_position) < 2.6:
            if int(clock * 2.0) % 2 == 0:
                Input.action_press("light")
            else:
                Input.action_release("light")
            touch_move = Vector2.ZERO
        elif near != null and player.car == null:
            var d: Vector3 = near.global_position - player.global_position
            var rel := d.rotated(Vector3.UP, -cam_yaw)
            touch_move = Vector2(rel.x, -rel.z).normalized()
            Input.action_release("light")
        elif player.car != null:
            touch_move = Vector2(0.3, 1.0)
    if _dbg_t < 1.0:
        return
    _dbg_t = 0.0
    var alive := 0
    for e in enemies:
        if e.alive:
            alive += 1
    var ne = find_nearest_enemy()
    var nes := "none"
    if ne != null:
        nes = "%s %s d=%.1f hp=%d" % [ne.kind, ne.state, ne.global_position.distance_to(player.global_position), int(ne.hp)]
    var cs := ""
    if player.car != null:
        cs = " car spd=%.1f pos=%s" % [player.car.speed, str(player.car.global_position.snapped(Vector3.ONE * 0.1))]
    print("cam=", camera.global_position, " rig=", cam_rig.global_position, " len=", spring.get_hit_length(), " current=", camera.current, " vp=", get_viewport().get_camera_3d())
    print("t=%.0f pos=%s hp=%d st=%d state=%s cash=%d alive=%d near=[%s] boss=%d/%d ph%d%s" % [clock, str(player.global_position.snapped(Vector3.ONE * 0.1)), int(player.hp), int(player.stamina), player.state, player.cash, alive, nes, int(boss.hp), int(boss.max_hp), boss.phase, cs])

func find_nearest_enemy():
    var best = null
    var bd := 1e9
    for e in enemies:
        if e.alive:
            var d: float = e.global_position.distance_to(player.global_position)
            if d < bd:
                bd = d
                best = e
    return best

func _handle_look(delta: float) -> void:
    var lx := Input.get_axis("look_left", "look_right")
    var ly := Input.get_axis("look_up", "look_down")
    if player.lock_target == null:
        cam_yaw -= lx * 2.6 * delta
        cam_pitch -= ly * 1.8 * delta
        cam_yaw -= touch_look.x * 0.0065
        cam_pitch -= touch_look.y * 0.005
    if absf(lx) + absf(ly) > 0.1 or touch_look.length() > 0.5:
        look_idle = 0.0
    else:
        look_idle += delta
    touch_look = Vector2.ZERO
    cam_pitch = clampf(cam_pitch, -1.15, 0.45)
    if just("lock"):
        toggle_lock()

func _update_camera(delta: float) -> void:
    var tgt: Vector3
    var in_car: bool = player.car != null
    if in_car:
        tgt = player.car.global_position + Vector3(0, 1.7, 0)
    else:
        tgt = player.global_position + Vector3(0, 1.55, 0)
    cam_rig.global_position = cam_rig.global_position.lerp(tgt, clampf(delta * 12.0, 0.0, 1.0))
    var lt = player.lock_target
    if lt != null and is_instance_valid(lt):
        var d: Vector3 = lt.global_position - player.global_position
        d.y = 0
        if d.length() > 0.5:
            cam_yaw = lerp_angle(cam_yaw, atan2(-d.x, -d.z), clampf(delta * 7.0, 0.0, 1.0))
        var want_pitch := -0.3 if lt != boss else -0.12
        cam_pitch = lerpf(cam_pitch, want_pitch, clampf(delta * 4.0, 0.0, 1.0))
    elif in_car and look_idle > 1.0:
        cam_yaw = lerp_angle(cam_yaw, player.car.yaw, clampf(delta * 2.5, 0.0, 1.0))
        cam_pitch = lerpf(cam_pitch, -0.2, clampf(delta * 2.0, 0.0, 1.0))
    cam_rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
    var want_len := 4.3
    if in_car:
        want_len = 7.5
    elif boss.alive and boss.engaged and player.global_position.distance_to(info.arena) < 26.0:
        want_len = 6.2
    spring.spring_length = lerpf(spring.spring_length, want_len, clampf(delta * 3.0, 0.0, 1.0))
    camera.h_offset = randf_range(-1.0, 1.0) * shake * 0.25
    camera.v_offset = randf_range(-1.0, 1.0) * shake * 0.25

func _animate_fires() -> void:
    var k := 0
    for f in fire_nodes:
        var l: OmniLight3D = f.get_meta("light")
        l.light_energy = 2.4 + sin(clock * 11.0 + k) * 0.3 + sin(clock * 23.0 + k * 2) * 0.2
        var fl: Array = f.get_meta("flames")
        for i in fl.size():
            var s := 1.0 + sin(clock * (9.0 + i * 3.0) + k) * 0.12
            fl[i].scale = Vector3(1.0, s, 1.0)
            fl[i].rotation.y = clock * (1.0 + i)
        k += 1

func shake_at(p: Vector3, amount: float) -> void:
    var d: float = player.global_position.distance_to(p)
    shake = maxf(shake, amount * clampf(1.0 - d / 25.0, 0.0, 1.0))

func sfx(name: String, pos: Vector3 = Vector3.INF) -> void:
    sfxn.play(name, pos)

func hitstop(t: float) -> void:
    if online:
        return
    Engine.time_scale = 0.08
    get_tree().create_timer(t, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

# ---------------------------------------------------------------- lock-on
func toggle_lock() -> void:
    if player.lock_target != null:
        player.lock_target = null
        return
    if player.car != null:
        return
    var cf := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
    var best = null
    var best_s := INF
    for e in enemies:
        if not e.alive:
            continue
        var d: Vector3 = e.global_position - player.global_position
        d.y = 0
        var dist := d.length()
        if dist > 22.0:
            continue
        var s := dist * (2.2 - cf.dot(d / maxf(dist, 0.01)))
        if s < best_s:
            best_s = s
            best = e
    player.lock_target = best
    if best == null:
        hud.toast("No target nearby")

func _update_lock() -> void:
    var lt = player.lock_target
    if lt == null:
        return
    if not is_instance_valid(lt) or not lt.alive or lt.global_position.distance_to(player.global_position) > 28.0:
        player.lock_target = null

# ---------------------------------------------------------------- interaction, rest and level up
func _interact_target() -> Dictionary:
    if player.car != null:
        return {"k": "exit", "text": "Get out"}
    if player.dead:
        return {}
    var p: Vector3 = player.global_position
    for i in fire_nodes.size():
        if p.distance_to(fire_nodes[i].position) < 3.2:
            return {"k": "fire", "i": i, "text": "Rest at %s" % info.fires[i].name}
    if p.distance_to(info.job_board) < 3.0:
        return {"k": "board", "text": "Abandon job" if not job.is_empty() else "Take a job"}
    var best = null
    var bd := 3.6
    for c in cars:
        var d: float = p.distance_to(c.global_position)
        if d < bd and not c.occupied():
            bd = d
            best = c
    if best != null:
        return {"k": "car", "c": best, "text": "Take the car"}
    return {}

func _handle_interact() -> void:
    if rest_menu:
        interact = {}
        return
    interact = _interact_target()
    if interact.is_empty() or not just("interact"):
        return
    match str(interact.k):
        "exit":
            player.exit_car()
        "car":
            player.enter_car(interact.c)
            hud.toast("W/S gas and brake, A/D steer, Space handbrake, E to get out")
        "fire":
            _rest(int(interact.i))
        "board":
            _job_board()

func _rest(i: int) -> void:
    last_fire = i
    player.hp = player.max_hp
    player.flasks = player.max_flasks
    player.stamina = player.max_stamina
    player.state = "idle"
    player.resting = true
    player.lock_target = null
    hud.big("CINDER KINDLED", Color(1.0, 0.6, 0.25), 2.5)
    sfx("kindle")
    if is_host():
        respawn_enemies()
    else:
        net.send({"t": "rest"})
    rest_menu = true
    hud.show_rest(true)

func _handle_rest_menu() -> void:
    if not rest_menu:
        return
    var far: bool = player.global_position.distance_to(fire_nodes[last_fire].position) > 4.0
    if far or get_move_input().length() > 0.4 or just("interact") or just("roll") or player.dead:
        close_rest()
        return
    if just("lvl1"):
        level_up("vig")
    elif just("lvl2"):
        level_up("end")
    elif just("lvl3"):
        level_up("str")

func close_rest() -> void:
    rest_menu = false
    player.resting = false
    hud.show_rest(false)
    if not touch_mode and playing:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func level_cost() -> int:
    return 250 + 150 * (int(levels.vig) + int(levels.end) + int(levels.str))

func level_up(stat: String) -> void:
    var cost := level_cost()
    if player.cash < cost:
        hud.toast("Need $%d to level up" % cost)
        return
    player.cash -= cost
    levels[stat] = int(levels[stat]) + 1
    match stat:
        "vig":
            player.max_hp += 15.0
            player.hp = player.max_hp
            hud.toast("Vigor up: max HP %d" % int(player.max_hp))
        "end":
            player.max_stamina += 15.0
            player.stamina = player.max_stamina
            hud.toast("Endurance up: max stamina %d" % int(player.max_stamina))
        "str":
            player.dmg_mult += 0.12
            hud.toast("Strength up: damage x%.2f" % player.dmg_mult)
    sfx("coin")
    hud.show_rest(true)

func respawn_enemies() -> void:
    for e in enemies:
        if e == boss and boss_defeated:
            continue
        e.respawn()

# ---------------------------------------------------------------- combat events
func target_valid(t) -> bool:
    if t == null or not is_instance_valid(t):
        return false
    if t == player:
        return not player.dead and player.car == null
    return t.can_target()

func find_target(e, rng: float = -1.0):
    var r: float = e.aggro if rng < 0.0 else rng
    var best = null
    var bd := r
    var cands: Array = [player]
    cands.append_array(puppets.values())
    for c in cands:
        if not target_valid(c):
            continue
        var p: Vector3 = c.global_position
        if e.kind == "boss":
            var off: Vector3 = p - info.arena
            off.y = 0
            if off.length() > float(info.arena_r) + 1.0:
                continue
        var d: float = p.distance_to(e.global_position)
        if d < bd:
            bd = d
            best = c
    return best

func player_hit_enemy(e, dmg: float, heavy: bool) -> void:
    hud.popup(e.top(), str(int(round(dmg))), Color(1.0, 0.95, 0.8) if not heavy else Color(1.0, 0.7, 0.3))
    e.flash = 1.0
    sfx("hit_heavy" if heavy else "hit", e.global_position)
    shake = maxf(shake, 0.25 if heavy else 0.12)
    if is_host():
        e.take_hit(dmg, player.global_position, heavy, my_id)
    else:
        net.send({"t": "h", "i": e.id, "d": snappedf(dmg, 0.1), "g": heavy, "x": snappedf(player.global_position.x, 0.1), "z": snappedf(player.global_position.z, 0.1)})

func on_enemy_killed(e, killer: int) -> void:
    if killer == my_id:
        player.cash += e.reward
        hud.popup(e.top() + Vector3(0, 0.4, 0), "+$%d" % e.reward, Color(1.0, 0.85, 0.3))
        sfx("coin")
    if e == boss:
        boss_defeated = true
        hud.big("KINGPIN FELLED", Color(1.0, 0.82, 0.35), 4.0)
        sfx("job")
    if online and is_host():
        net.send({"t": "ed", "i": e.id, "k": killer})

func on_boss_phase2() -> void:
    hud.big("THE KINGPIN IGNITES", Color(1.0, 0.35, 0.1), 2.5)
    sfx("roar", boss.global_position)
    shake_at(boss.global_position, 1.0)

func on_player_hurt(amount: float) -> void:
    if amount <= 0.0:
        return
    hud.hurt = 1.0
    shake = maxf(shake, 0.35)
    sfx("hurt")

func on_flask() -> void:
    sfx("flask")
    hud.popup(player.global_position + Vector3(0, 2.1, 0), "+HP", Color(1.0, 0.6, 0.3))

func on_crash(spd: float) -> void:
    shake = maxf(shake, clampf(spd / 30.0, 0.2, 0.8))
    sfx("crash", player.global_position)

func on_player_died(pos: Vector3) -> void:
    hud.big("YOU DIED", Color(0.72, 0.06, 0.05), 3.5)
    sfx("death")
    if rest_menu:
        close_rest()
    if bag != null:
        bag.queue_free()
        bag = null
        if bag_amount > 0:
            hud.toast("Your old dropped cash is gone.")
    bag_amount = 0
    if player.cash > 0:
        bag_amount = player.cash
        player.cash = 0
        bag = World.make_bag(self, pos)
    respawn_t = 3.6
    if str(job.get("kind", "")) == "delivery" and int(job.get("stage", 0)) == 1:
        _job_fail("You dropped the package.")

func _respawn() -> void:
    player.respawn(fire_pos(last_fire))
    cam_yaw = 0.0
    if not online:
        respawn_enemies()
    if bag != null:
        hud.toast("Recover your $%d where you fell (green beam)." % bag_amount)

func _update_bag() -> void:
    if bag == null or player.dead:
        return
    var d: float = player.global_position.distance_to(bag.position)
    if d < 2.0:
        player.cash += bag_amount
        hud.big("CASH RECOVERED  +$%d" % bag_amount, Color(0.4, 1.0, 0.55), 2.0)
        sfx("coin")
        bag.queue_free()
        bag = null
        bag_amount = 0

# ---------------------------------------------------------------- jobs
func _job_board() -> void:
    if not job.is_empty():
        hud.toast("Job abandoned: " + str(job.title))
        _clear_job()
        return
    var kinds := ["delivery", "hideout", "kingpin"]
    var k: String = kinds[job_cycle % 3]
    job_cycle += 1
    if k == "kingpin" and boss_defeated:
        k = kinds[job_cycle % 3]
        job_cycle += 1
    match k:
        "delivery":
            job = {"kind": k, "title": "Hot Package", "stage": 0, "target": info.package, "desc": "Grab the package (cyan crate)", "pay": 600}
            info.package_node.visible = true
        "hideout":
            job = {"kind": k, "title": "Clear the Rat Nest", "target": info.hideout, "desc": "Kill everyone in the Rat Nest", "pay": 1000}
            if is_host() and _hideout_left() == 0:
                for e in enemies:
                    if e.tag == "hideout":
                        e.respawn()
        "kingpin":
            job = {"kind": k, "title": "Bring Down the Kingpin", "target": info.arena, "desc": "Kill the Kingpin in the Foundry", "pay": 5000}
    hud.big("JOB: " + str(job.title).to_upper(), Color(0.4, 0.95, 1.0), 2.5)
    hud.toast(str(job.desc) + " - follow the gold beam.")
    sfx("job")
    _place_beam()

func _place_beam() -> void:
    var b: MeshInstance3D = info.beam
    if job.is_empty():
        b.visible = false
        return
    b.visible = true
    var t: Vector3 = job.target
    b.global_position = Vector3(t.x, 35.0, t.z)

func _hideout_left() -> int:
    var n := 0
    for e in enemies:
        if e.tag == "hideout" and e.alive:
            n += 1
    return n

func _update_jobs(delta: float) -> void:
    if job.is_empty():
        return
    var p: Vector3 = player.global_position
    var flat := Vector2(p.x, p.z)
    var t: Vector3 = job.target
    var dist := flat.distance_to(Vector2(t.x, t.z))
    match str(job.kind):
        "delivery":
            if int(job.stage) == 0:
                if dist < 4.0 and not player.dead:
                    job.stage = 1
                    job.target = info.drop
                    job.timer = 75.0
                    job.desc = "Deliver the package"
                    info.package_node.visible = false
                    hud.big("PACKAGE GRABBED", Color(0.4, 0.95, 1.0), 2.0)
                    hud.toast("Get it to the drop before the timer runs out. A car helps.")
                    sfx("coin")
                    _place_beam()
            else:
                job.timer = float(job.timer) - delta
                if dist < 6.0:
                    var bonus := int(float(job.timer)) * 8
                    _job_done(int(job.pay) + bonus)
                elif float(job.timer) <= 0.0:
                    _job_fail("Too slow. The buyer walked.")
        "hideout":
            var left := _hideout_left()
            job.desc = "Rat Nest: %d left" % left
            if left == 0:
                _job_done(int(job.pay))
        "kingpin":
            if boss_defeated:
                _job_done(int(job.pay))

func _job_done(pay: int) -> void:
    player.cash += pay
    hud.big("JOB COMPLETE  +$%d" % pay, Color(1.0, 0.82, 0.35), 3.0)
    sfx("job")
    _clear_job()

func _job_fail(why: String) -> void:
    hud.big("JOB FAILED", Color(0.9, 0.3, 0.25), 2.5)
    hud.toast(why)
    _clear_job()

func _clear_job() -> void:
    job = {}
    info.package_node.visible = false
    _place_beam()

func job_text() -> String:
    if job.is_empty():
        return ""
    var s := str(job.title) + ": " + str(job.desc)
    if job.has("timer"):
        s += "  (%ds)" % int(ceil(float(job.timer)))
    return s

# ---------------------------------------------------------------- networking
func _on_net(m: Dictionary) -> void:
    if m.has("f"):
        var payload = m.get("m")
        if payload is Dictionary:
            _peer(int(m.f), payload)
        return
    match str(m.get("t", "")):
        "welcome":
            my_id = int(m.id)
            host_id = int(m.host)
            room = str(m.code)
            online = true
            _set_authority()
            if not playing:
                _begin()
                if params.has("tp"):
                    _teleport(str(params.tp))
            hud.toast("Room %s: share this code so friends can join." % room)
            if my_id != host_id:
                hud.toast("You joined someone else's world.")
        "join":
            hud.toast("%s joined the room" % str(m.get("name", "A player")))
        "leave":
            _remove_puppet(int(m.id))
            hud.toast("%s left the room" % str(m.get("name", "A player")))
        "host":
            host_id = int(m.id)
            _set_authority()
            if is_host():
                hud.toast("You are now the host.")
        "error":
            hud.set_status(str(m.get("msg", "Could not join")))

func _on_net_closed(reason: String) -> void:
    if online:
        online = false
        my_id = 1
        host_id = 1
        _set_authority()
        for id in puppets.keys():
            _remove_puppet(id)
        hud.toast("Disconnected (%s). You're playing solo now." % reason)
        room = ""
    elif not playing:
        if hud.status_text().begins_with("Opening") or hud.status_text().begins_with("Joining"):
            hud.set_status("Couldn't connect: " + reason)

func _peer(f: int, m: Dictionary) -> void:
    match str(m.get("t", "")):
        "p":
            _puppet_update(f, m)
        "e":
            if not is_host():
                boss_defeated = bool(m.get("bd", false))
                for row in m.get("a", []):
                    var i := int(row[0])
                    if i >= 0 and i < enemies.size():
                        enemies[i].apply_net(row)
        "ea":
            if not is_host():
                var e = _enemy(int(m.get("i", -1)))
                if e != null:
                    e.remote_attack(int(m.get("k", 0)), float(m.get("r", 0)))
        "ed":
            if not is_host():
                var e = _enemy(int(m.get("i", -1)))
                if e != null:
                    if e.alive:
                        e.die_visual()
                    on_enemy_killed(e, int(m.get("k", 0)))
        "h":
            if is_host():
                var e = _enemy(int(m.get("i", -1)))
                if e != null and e.alive:
                    e.take_hit(float(m.get("d", 0)), Vector3(float(m.get("x", 0)), 0, float(m.get("z", 0))), bool(m.get("g", false)), f)
        "rest":
            if is_host():
                respawn_enemies()
        "p2":
            if not is_host():
                boss.phase = 2
                on_boss_phase2()

func _enemy(i: int):
    if i >= 0 and i < enemies.size():
        return enemies[i]
    return null

func _puppet_update(f: int, m: Dictionary) -> void:
    var pp = puppets.get(f)
    if pp == null:
        pp = PuppetScript.new()
        add_child(pp)
        pp.setup(self, f, m)
        puppets[f] = pp
    pp.apply(m)
    var ci := int(m.get("c", -1))
    if pp.car_idx != ci:
        if pp.car_idx >= 0 and pp.car_idx < cars.size() and cars[pp.car_idx].remote_driver == f:
            cars[pp.car_idx].remote_driver = -1
            cars[pp.car_idx].speed = 0.0
        pp.car_idx = ci
    if ci >= 0 and ci < cars.size():
        var c = cars[ci]
        if not c.driver_local:
            c.remote_driver = f
            c.net_target(Vector3(float(m.get("cx", 0)), float(m.get("cy", 0)), float(m.get("cz", 0))), float(m.get("cr", 0)), float(m.get("cs", 0)))

func _remove_puppet(id: int) -> void:
    var pp = puppets.get(id)
    if pp == null:
        return
    if pp.car_idx >= 0 and pp.car_idx < cars.size() and cars[pp.car_idx].remote_driver == id:
        cars[pp.car_idx].remote_driver = -1
    pp.queue_free()
    puppets.erase(id)

func _net_tick(delta: float) -> void:
    if not online or not net.is_open():
        return
    send_t -= delta
    if send_t <= 0.0:
        send_t = 1.0 / 15.0
        var p: Vector3 = player.global_position
        var m := {"t": "p", "x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.01), "r": snappedf(player.yaw, 0.01),
            "s": "rest" if player.resting else str(player.state), "ft": snappedf(player.st, 0.01), "hp": int(player.hp), "mh": int(player.max_hp),
            "n": player_name, "co": my_color.to_html(false), "c": -1}
        if player.car != null:
            var c = player.car
            m.c = c.idx
            m.cx = snappedf(c.global_position.x, 0.01)
            m.cy = snappedf(c.global_position.y, 0.01)
            m.cz = snappedf(c.global_position.z, 0.01)
            m.cr = snappedf(c.yaw, 0.01)
            m.cs = snappedf(c.speed, 0.1)
        net.send(m)
    if is_host():
        snap_t -= delta
        if snap_t <= 0.0:
            snap_t = 0.1
            var rows: Array = []
            for e in enemies:
                rows.append(e.net_row())
            net.send({"t": "e", "a": rows, "bd": boss_defeated})
    for id in puppets.keys():
        if clock - float(puppets[id].last_seen) > 8.0:
            _remove_puppet(id)
    if OS.has_feature("web"):
        _web_t -= delta
        if _web_t <= 0.0:
            _web_t = 0.5
            var alive := 0
            for e in enemies:
                if e.alive:
                    alive += 1
            var st := {"room": room, "id": my_id, "host": host_id, "peers": puppets.size(), "alive": alive, "cash": player.cash, "x": snappedf(player.global_position.x, 0.1), "z": snappedf(player.global_position.z, 0.1)}
            JavaScriptBridge.eval("window.ccState=" + JSON.stringify(st) + ";", true)

# ---------------------------------------------------------------- automated test scenarios (?auto=...)
func _run_auto() -> void:
    if auto.begins_with("host") or auto.begins_with("join"):
        hud.name_edit.text = str(params.get("name", "Tester"))
        if auto.begins_with("host"):
            host_game()
        else:
            join_game(str(params.get("room", "")))
        return
    start_solo()
    player.cash = 1200
    _teleport(auto)

func _teleport(kind: String) -> void:
    match kind:
        "fight":
            player.global_position = Vector3(-26, 0, -66)
            player.yaw = 0.0
            cam_yaw = 0.0
        "car":
            var c = cars[0]
            player.enter_car(c)
            cam_yaw = c.yaw
        "boss", "boss2":
            player.global_position = info.arena + Vector3(-9, 0, 0)
            player.yaw = -PI / 2
            cam_yaw = -PI / 2
            if auto == "boss2":
                boss.take_hit(boss.max_hp * 0.52, player.global_position, false, my_id)
        "hideout":
            player.global_position = info.hideout + Vector3(0, 0, -24)
            player.yaw = PI
            cam_yaw = PI
        "rest":
            _rest(0)
        "job":
            _job_board()
    cam_rig.global_position = player.global_position + Vector3(0, 1.6, 0)
