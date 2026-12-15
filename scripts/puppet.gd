extends Node3D
## Another player in the room, driven by their network updates.
const Model = preload("res://scripts/model.gd")
const SLEN := {"light": 0.55, "heavy": 0.95, "roll": 0.62, "flask": 1.1, "hurt": 0.42}

var main
var pid := 0
var model: Node3D
var label: Label3D
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var state := "idle"
var st := 0.0
var hp := 100.0
var max_hp := 100.0
var car_idx := -1
var pname := "Player"
var last_seen := 0.0
var speed := 0.0
var color := Color(0.2, 0.45, 0.7)

func setup(m, id: int, msg: Dictionary) -> void:
    main = m
    pid = id
    color = Color.html(str(msg.get("co", "3377aa")))
    model = Model.humanoid(color, Color(0.86, 0.72, 0.6), "sword", 1.0, true)
    add_child(model)
    label = Label3D.new()
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.position.y = 2.35
    label.font_size = 44
    label.pixel_size = 0.005
    label.outline_size = 8
    label.no_depth_test = true
    label.modulate = color.lightened(0.4)
    add_child(label)
    net_pos = Vector3(float(msg.get("x", 0)), float(msg.get("y", 0)), float(msg.get("z", 0)))
    position = net_pos

func apply(m: Dictionary) -> void:
    net_pos = Vector3(float(m.get("x", 0)), float(m.get("y", 0)), float(m.get("z", 0)))
    net_yaw = float(m.get("r", 0))
    var s := str(m.get("s", "idle"))
    if s != state:
        state = s
        st = float(m.get("ft", 0))
    hp = float(m.get("hp", 100))
    max_hp = float(m.get("mh", 100))
    pname = str(m.get("n", "Player"))
    label.text = pname
    last_seen = main.clock

func can_target() -> bool:
    return state != "dead" and car_idx < 0

func _process(delta: float) -> void:
    var prev := position
    if position.distance_to(net_pos) > 8.0:
        position = net_pos
    else:
        position = position.lerp(net_pos, clampf(delta * 12.0, 0.0, 1.0))
    speed = (position - prev).length() / maxf(delta, 0.001)
    model.rotation.y = lerp_angle(model.rotation.y, net_yaw, clampf(delta * 14.0, 0.0, 1.0))
    st += delta
    visible = car_idx < 0
    var ps := state
    var t := st
    if state == "idle" or state == "run" or state == "block":
        if state != "block":
            ps = "run" if speed > 0.6 else "idle"
        t = main.clock
    var sl: float = SLEN.get(state, 1.0)
    Model.pose(model, ps, t, clampf(st / sl, 0.0, 1.0), speed)
