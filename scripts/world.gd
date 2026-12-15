extends RefCounted
## Builds Cinder City: roads, blocks, the plaza, the Rat Nest hideout, the Foundry arena, lamps and fires.
const Model = preload("res://scripts/model.gd")

const P := 52.0
const B := 40.0
const EDGE := 136.0
const LINES := [-130.0, -78.0, -26.0, 26.0, 78.0, 130.0]

const BUILDING_SHADER := """
shader_type spatial;
uniform vec4 base_color : source_color = vec4(0.16, 0.15, 0.17, 1.0);
uniform float seed = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453); }
void fragment() {
    ALBEDO = base_color.rgb;
    ROUGHNESS = 0.92;
    if (abs(wnorm.y) < 0.5) {
        vec2 uv = abs(wnorm.x) > 0.5 ? wpos.zy : wpos.xy;
        vec2 g = uv / vec2(3.0, 3.6);
        vec2 cell = floor(g);
        vec2 f = fract(g);
        float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.78);
        win *= step(2.8, wpos.y);
        float r = h(cell);
        float lit = step(0.7, r);
        vec3 wc = mix(vec3(1.0, 0.62, 0.3), vec3(0.55, 0.75, 1.0), step(0.93, r));
        ALBEDO = mix(base_color.rgb, vec3(0.04, 0.045, 0.06), win);
        EMISSION = wc * win * lit * 1.7;
        ROUGHNESS = mix(0.92, 0.2, win);
    }
}
"""

static var _shader: Shader
static var opts := {}
static var batch := {}

## Records static geometry; flush() merges it into one mesh per 52 m chunk (one surface per material).
static func bmesh(m: Mesh, material: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
    var key := Vector2i(int(floor((pos.x + 26.0) / P)), int(floor((pos.z + 26.0) / P)))
    if not batch.has(key):
        batch[key] = []
    batch[key].append([m, material, Model.tf(pos, rot)])

static func flush(root: Node3D) -> void:
    for key in batch.keys():
        var mi := Model.add_merged(root, batch[key])
        mi.name = "Chunk_%d_%d" % [key.x, key.y]
    batch.clear()

static func bmat(c: Color, seed: float) -> Material:
    if opts.has("plainb"):
        return Model.mat(c)
    if _shader == null:
        _shader = Shader.new()
        _shader.code = BUILDING_SHADER
    var m := ShaderMaterial.new()
    m.shader = _shader
    m.set_shader_parameter("base_color", c)
    m.set_shader_parameter("seed", seed)
    return m

static func sbox(root: Node3D, pos: Vector3, size: Vector3, material: Material, collide: bool = true, yaw: float = 0.0) -> void:
    bmesh(Model.box(size), material, pos, Vector3(0, yaw, 0))
    if collide:
        var sb := StaticBody3D.new()
        sb.collision_layer = 1
        sb.collision_mask = 0
        sb.position = pos
        sb.rotation.y = yaw
        var cs := CollisionShape3D.new()
        var bs := BoxShape3D.new()
        bs.size = size
        cs.shape = bs
        sb.add_child(cs)
        root.add_child(sb)

static func build(root: Node3D) -> Dictionary:
    var rng := RandomNumberGenerator.new()
    rng.seed = 7041
    var info := {"roads": [], "buildings": [], "fires": [], "spawns": [], "cars": [], "fire_nodes": []}
    _env(root)
    var ground := StaticBody3D.new()
    ground.collision_layer = 1
    var gcs := CollisionShape3D.new()
    var gbs := BoxShape3D.new()
    gbs.size = Vector3(420, 2, 420)
    gcs.shape = gbs
    gcs.position.y = -1.0
    ground.add_child(gcs)
    root.add_child(ground)
    var gmat := Model.mat(Color(0.12, 0.11, 0.11))
    var rmat := Model.mat(Color(0.07, 0.07, 0.08), 0.0, 0.45, 0.1)
    var swmat := Model.mat(Color(0.24, 0.23, 0.23))
    var linemat := Model.mat(Color(0.85, 0.62, 0.22), 0.35)
    for gi in range(-3, 4):
        for gj in range(-3, 4):
            bmesh(Model.box(Vector3(P, 0.1, P)), gmat, Vector3(gi * P, -0.05, gj * P))
    # roads, split into tile-sized pieces so lamps light them correctly
    for L in LINES:
        var inner: bool = absf(L) < 100.0
        info.roads.append(Rect2(L - 6.0, -EDGE, 12.0, EDGE * 2.0))
        info.roads.append(Rect2(-EDGE, L - 6.0, EDGE * 2.0, 12.0))
        for g in range(-3, 4):
            var a0 := maxf(g * P - 26.0, -EDGE)
            var a1 := minf(g * P + 26.0, EDGE)
            if a1 <= a0:
                continue
            var mid := (a0 + a1) * 0.5
            var ln := a1 - a0
            bmesh(Model.box(Vector3(12, 0.04, ln)), rmat, Vector3(L, 0.02, mid))
            bmesh(Model.box(Vector3(ln, 0.04, 12)), rmat, Vector3(mid, 0.03, L))
            if inner:
                bmesh(Model.box(Vector3(0.22, 0.02, ln)), linemat, Vector3(L, 0.05, mid))
                bmesh(Model.box(Vector3(ln, 0.02, 0.22)), linemat, Vector3(mid, 0.055, L))
    var bmats: Array = []
    var bcols := [Color(0.17, 0.15, 0.16), Color(0.2, 0.16, 0.13), Color(0.13, 0.14, 0.17), Color(0.22, 0.2, 0.19), Color(0.15, 0.12, 0.12)]
    for i in bcols.size():
        bmats.append(bmat(bcols[i], float(i) * 3.7))
    var neon := [Color(1.0, 0.2, 0.55), Color(0.2, 0.9, 1.0), Color(1.0, 0.55, 0.1), Color(0.6, 0.3, 1.0)]
    for i in range(-2, 3):
        for j in range(-2, 3):
            if opts.has("nob"):
                continue
            var c := Vector3(i * P, 0, j * P)
            bmesh(Model.box(Vector3(B, 0.1, B)), swmat, c + Vector3(0, 0.05, 0))
            var kind := "city"
            if i == 0 and j == 0:
                kind = "plaza"
            elif i == -2 and j == 2:
                kind = "hideout"
            elif i == 2 and j == -2:
                kind = "arena"
            elif (i == 1 and j == 1) or (i == -1 and j == -1) or (i == -2 and j == -1):
                kind = "park"
            match kind:
                "city":
                    for lx in [-10.0, 10.0]:
                        for lz in [-10.0, 10.0]:
                            if rng.randf() > 0.85:
                                continue
                            var w := rng.randf_range(11.0, 16.5)
                            var d := rng.randf_range(11.0, 16.5)
                            var h := rng.randf_range(8.0, 34.0)
                            if absf(i) + absf(j) <= 1:
                                h += 10.0
                            var bp := c + Vector3(lx + rng.randf_range(-1.2, 1.2), h * 0.5, lz + rng.randf_range(-1.2, 1.2))
                            sbox(root, bp, Vector3(w, h, d), bmats[rng.randi() % bmats.size()])
                            info.buildings.append(Rect2(bp.x - w * 0.5, bp.z - d * 0.5, w, d))
                            if rng.randf() < 0.5:
                                sbox(root, bp + Vector3(rng.randf_range(-2, 2), h * 0.5 + 0.8, rng.randf_range(-2, 2)), Vector3(2.5, 1.6, 2.0), Model.mat(Color(0.25, 0.25, 0.27)), false)
                            if rng.randf() < 0.4:
                                var nc: Color = neon[rng.randi() % neon.size()]
                                var sx := signf(lx)
                                bmesh(Model.box(Vector3(0.25, 2.2, 4.0)), Model.mat(nc, 3.0), Vector3(bp.x + sx * (w * 0.5 + 0.15), rng.randf_range(4.0, 8.0), bp.z))
                "park":
                    bmesh(Model.box(Vector3(B - 2, 0.12, B - 2)), Model.mat(Color(0.09, 0.13, 0.08)), c + Vector3(0, 0.07, 0))
                    for k in 9:
                        var tp := c + Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16))
                        _tree(root, tp, rng.randf_range(0.8, 1.4))
                    for k in 3:
                        sbox(root, c + Vector3(rng.randf_range(-12, 12), 0.4, rng.randf_range(-12, 12)), Vector3(2.4, 0.8, 0.7), Model.mat(Color(0.25, 0.17, 0.1)))
                "plaza":
                    bmesh(Model.cyl(14.0, 14.0, 0.14, 16), Model.mat(Color(0.2, 0.18, 0.17)), c + Vector3(0, 0.08, 0))
                    sbox(root, c + Vector3(-11, 1.2, -11), Vector3(3, 2.4, 3), Model.mat(Color(0.3, 0.29, 0.28)))
                    var statue := Model.humanoid(Color(0.32, 0.31, 0.3), Color(0.32, 0.31, 0.3), "sword", 1.7, true, Color(0.3, 0.3, 0.3))
                    statue.position = c + Vector3(-11, 2.4, -11)
                    statue.rotation.y = PI * 0.75
                    root.add_child(statue)
                    Model.pose(statue, "heavy", 0.0, 0.4, 0.0)
                    for k in 6:
                        var a := float(k) / 6.0 * TAU + 0.3
                        var ph := rng.randf_range(1.5, 5.0)
                        sbox(root, c + Vector3(cos(a) * 16.5, ph * 0.5, sin(a) * 16.5), Vector3(1.4, ph, 1.4), Model.mat(Color(0.28, 0.26, 0.25)))
                    _job_board(root, c + Vector3(8, 0, -8), info)
                "hideout":
                    _hideout(root, c, rng, info)
                "arena":
                    _arena(root, c, info)
    # lamps at intersections
    for x in [-78.0, -26.0, 26.0, 78.0]:
        for z in [-78.0, -26.0, 26.0, 78.0]:
            if not opts.has("nol"):
                _lamp(root, Vector3(x + 7.2, 0, z + 7.2))
    # boundary walls and a distant skyline
    var wmat := Model.mat(Color(0.1, 0.09, 0.1))
    for s in [-1.0, 1.0]:
        sbox(root, Vector3(0, 4, s * 140.0), Vector3(282, 8, 2), wmat)
        sbox(root, Vector3(s * 140.0, 4, 0), Vector3(2, 8, 282), wmat)
    for k in (0 if opts.has("nos") else 36):
        var a := float(k) / 36.0 * TAU
        var r := rng.randf_range(175.0, 215.0)
        var h := rng.randf_range(30.0, 95.0)
        sbox(root, Vector3(cos(a) * r, h * 0.5, sin(a) * r), Vector3(rng.randf_range(14, 26), h, rng.randf_range(14, 26)), bmats[k % bmats.size()], false)
    # fires
    var fires := [
        {"name": "Ember Square", "pos": Vector3(0, 0, 0)},
        {"name": "Rat Nest Gate", "pos": Vector3(-100, 0, 82.5)},
        {"name": "Foundry Gate", "pos": Vector3(81.5, 0, -110)},
    ]
    for f in fires:
        info.fires.append(f)
        info.fire_nodes.append(_fire(root, f.pos))
    # enemy spawns at intersections (the plaza corners stay safe)
    var brute_at := [Vector2(78, 78), Vector2(-78, -78), Vector2(78, -26), Vector2(-26, 78)]
    for x in [-78.0, -26.0, 26.0, 78.0]:
        for z in [-78.0, -26.0, 26.0, 78.0]:
            if absf(x) == 26.0 and absf(z) == 26.0:
                continue
            for k in 2:
                info.spawns.append({"kind": "thug", "pos": Vector3(x + rng.randf_range(-4, 4), 0, z + rng.randf_range(-4, 4)), "tag": "street"})
            if Vector2(x, z) in brute_at:
                info.spawns.append({"kind": "brute", "pos": Vector3(x + 3, 0, z - 3), "tag": "street"})
    # cars
    var car_defs := [
        [Vector3(-23, 0, 10), 0.0], [Vector3(23, 0, -10), PI], [Vector3(10, 0, 29), -PI / 2], [Vector3(-10, 0, -29), PI / 2],
        [Vector3(81, 0, 40), 0.0], [Vector3(-81, 0, -40), PI], [Vector3(-60, 0, 75), -PI / 2],
    ]
    for cd in car_defs:
        info.cars.append({"pos": cd[0], "yaw": cd[1]})
    info["package"] = Vector3(-60, 0, -30.5)
    info["drop"] = Vector3(100, 0, 78)
    info["spawn"] = Vector3(0, 0, 4.0)
    info["package_node"] = _package(root, info.package)
    info["beam"] = _beam(root, Color(1.0, 0.8, 0.25))
    flush(root)
    return info

static func _env(root: Node3D) -> void:
    var we := WorldEnvironment.new()
    var env := Environment.new()
    var sky := Sky.new()
    var psm := ProceduralSkyMaterial.new()
    psm.sky_top_color = Color(0.03, 0.03, 0.07)
    psm.sky_horizon_color = Color(0.34, 0.14, 0.11)
    psm.ground_horizon_color = Color(0.22, 0.1, 0.08)
    psm.ground_bottom_color = Color(0.02, 0.02, 0.03)
    psm.sky_curve = 0.1
    psm.sun_angle_max = 20.0
    sky.sky_material = psm
    env.background_mode = Environment.BG_SKY
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.34, 0.31, 0.44)
    env.ambient_light_energy = 0.6
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.15
    env.fog_enabled = true
    env.fog_light_color = Color(0.17, 0.1, 0.12)
    env.fog_density = 0.013
    env.fog_sky_affect = 0.55
    env.glow_enabled = true
    env.glow_intensity = 0.8
    env.glow_bloom = 0.05
    if opts.has("nosky"):
        env.background_mode = Environment.BG_COLOR
        env.background_color = Color(0.2, 0.1, 0.1)
    if opts.has("noglow"):
        env.glow_enabled = false
    if opts.has("nofog"):
        env.fog_enabled = false
    we.environment = env
    root.add_child(we)
    var moon := DirectionalLight3D.new()
    moon.rotation_degrees = Vector3(-40, 140, 0)
    moon.light_color = Color(0.55, 0.6, 0.9)
    moon.light_energy = 0.5
    moon.shadow_enabled = not opts.has("noshadow")
    moon.directional_shadow_max_distance = 55.0
    root.add_child(moon)

static func _tree(root: Node3D, p: Vector3, s: float) -> void:
    bmesh(Model.cyl(0.15 * s, 0.22 * s, 2.2 * s, 6), Model.mat(Color(0.18, 0.12, 0.08)), p + Vector3(0, 1.1 * s, 0))
    bmesh(Model.cyl(0.0, 1.6 * s, 3.4 * s, 7), Model.mat(Color(0.08, 0.14, 0.09)), p + Vector3(0, 3.6 * s, 0))
    var sb := StaticBody3D.new()
    sb.position = p + Vector3(0, 1.1, 0)
    var cs := CollisionShape3D.new()
    var cy := CylinderShape3D.new()
    cy.radius = 0.3 * s
    cy.height = 2.2
    cs.shape = cy
    sb.add_child(cs)
    root.add_child(sb)

static func _lamp(root: Node3D, p: Vector3) -> void:
    var pole := Model.mat(Color(0.12, 0.12, 0.13), 0.0, 0.5, 0.6)
    sbox(root, p + Vector3(0, 3.0, 0), Vector3(0.22, 6.0, 0.22), pole)
    bmesh(Model.box(Vector3(0.12, 0.12, 2.2)), pole, p + Vector3(0, 5.9, -1.0))
    bmesh(Model.box(Vector3(0.5, 0.18, 0.7)), Model.mat(Color(1.0, 0.72, 0.4), 4.0), p + Vector3(0, 5.8, -2.0))
    var l := OmniLight3D.new()
    l.position = p + Vector3(0, 5.4, -2.0)
    l.light_color = Color(1.0, 0.62, 0.3)
    l.light_energy = 1.7
    l.omni_range = 17.0
    l.omni_attenuation = 1.2
    root.add_child(l)

static func _fire(root: Node3D, p: Vector3) -> Node3D:
    var n := Node3D.new()
    n.position = p
    root.add_child(n)
    var stone := Model.mat(Color(0.25, 0.23, 0.22))
    for k in 9:
        var a := float(k) / 9.0 * TAU
        bmesh_rel(p, Model.box(Vector3(0.4, 0.3, 0.32)), stone, Vector3(cos(a) * 0.9, 0.15, sin(a) * 0.9), Vector3(0, -a, 0))
    var log_m := Model.mat(Color(0.12, 0.08, 0.05))
    for k in 3:
        bmesh_rel(p, Model.box(Vector3(0.16, 0.16, 1.3)), log_m, Vector3(0, 0.2, 0), Vector3(0.25, float(k) * PI / 3.0, 0))
    bmesh_rel(p, Model.box(Vector3(0.06, 1.2, 0.1)), Model.mat(Color(0.5, 0.48, 0.45), 0.0, 0.3, 0.7), Vector3(0.05, 0.8, 0), Vector3(0, 0, 0.12))
    bmesh_rel(p, Model.box(Vector3(0.3, 0.05, 0.08)), Model.mat(Color(0.4, 0.3, 0.15)), Vector3(0.12, 1.35, 0), Vector3(0, 0, 0.12))
    var flames: Array = []
    var cols := [Color(1.0, 0.35, 0.05), Color(1.0, 0.6, 0.15), Color(1.0, 0.85, 0.4)]
    for k in 3:
        var s := 1.0 - float(k) * 0.25
        flames.append(Model.add_mesh(n, Model.cyl(0.0, 0.42 * s, 1.2 * s, 6), Model.mat(cols[k], 4.0), Vector3(0, 0.6 * s + 0.15, 0)))
    var l := OmniLight3D.new()
    l.position = Vector3(0, 1.3, 0)
    l.light_color = Color(1.0, 0.5, 0.18)
    l.light_energy = 2.6
    l.omni_range = 13.0
    n.add_child(l)
    var lbl := Label3D.new()
    lbl.text = "CINDER FIRE"
    lbl.position = Vector3(0, 2.6, 0)
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 40
    lbl.pixel_size = 0.006
    lbl.modulate = Color(1.0, 0.7, 0.4, 0.8)
    lbl.outline_size = 6
    n.add_child(lbl)
    n.set_meta("light", l)
    n.set_meta("flames", flames)
    return n

static func bmesh_rel(origin: Vector3, m: Mesh, material: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
    bmesh(m, material, origin + pos, rot)

static func _job_board(root: Node3D, p: Vector3, info: Dictionary) -> void:
    sbox(root, p + Vector3(0, 1.3, 0), Vector3(1.4, 2.6, 0.5), Model.mat(Color(0.15, 0.15, 0.18), 0.0, 0.4, 0.5))
    bmesh(Model.box(Vector3(1.15, 1.4, 0.05)), Model.mat(Color(0.2, 0.85, 1.0), 2.5), p + Vector3(0, 1.6, 0.27))
    var lbl := Label3D.new()
    lbl.text = "JOBS"
    lbl.position = p + Vector3(0, 3.3, 0)
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 56
    lbl.pixel_size = 0.007
    lbl.modulate = Color(0.4, 0.95, 1.0)
    lbl.outline_size = 8
    root.add_child(lbl)
    var l := OmniLight3D.new()
    l.position = p + Vector3(0, 1.8, 1.2)
    l.light_color = Color(0.3, 0.8, 1.0)
    l.light_energy = 1.2
    l.omni_range = 6.0
    root.add_child(l)
    info["job_board"] = p + Vector3(0, 0, 1.0)

static func _hideout(root: Node3D, c: Vector3, rng: RandomNumberGenerator, info: Dictionary) -> void:
    var wm := Model.mat(Color(0.22, 0.17, 0.12), 0.0, 0.7, 0.4)
    var h := 5.0
    sbox(root, c + Vector3(-11.5, h * 0.5, -18), Vector3(13, h, 1), wm)
    sbox(root, c + Vector3(11.5, h * 0.5, -18), Vector3(13, h, 1), wm)
    sbox(root, c + Vector3(0, h * 0.5, 18), Vector3(36, h, 1), wm)
    sbox(root, c + Vector3(-18, h * 0.5, 0), Vector3(1, h, 36), wm)
    sbox(root, c + Vector3(18, h * 0.5, 0), Vector3(1, h, 36), wm)
    var cont := [Color(0.45, 0.15, 0.1), Color(0.12, 0.25, 0.35), Color(0.3, 0.32, 0.15)]
    var spots := [Vector3(-9, 0, -6), Vector3(8, 0, -3), Vector3(-4, 0, 9), Vector3(10, 0, 11)]
    for k in spots.size():
        sbox(root, c + spots[k] + Vector3(0, 1.3, 0), Vector3(6, 2.6, 2.5), Model.mat(cont[k % 3], 0.0, 0.6, 0.4), true, rng.randf_range(-0.6, 0.6))
    for k in 5:
        sbox(root, c + Vector3(rng.randf_range(-14, 14), 0.5, rng.randf_range(-14, 14)), Vector3(1, 1, 1), Model.mat(Color(0.35, 0.25, 0.14)))
    var l := OmniLight3D.new()
    l.position = c + Vector3(0, 4, 0)
    l.light_color = Color(0.9, 0.3, 0.2)
    l.light_energy = 1.5
    l.omni_range = 22.0
    root.add_child(l)
    var sign := Label3D.new()
    sign.text = "RAT NEST"
    sign.position = c + Vector3(0, 6.2, -18.6)
    sign.font_size = 96
    sign.pixel_size = 0.012
    sign.modulate = Color(1.0, 0.3, 0.25)
    sign.outline_size = 10
    root.add_child(sign)
    info["hideout"] = c
    var hs := [Vector3(-5, 0, -10), Vector3(5, 0, -8), Vector3(0, 0, 2), Vector3(-12, 0, 4), Vector3(12, 0, 4), Vector3(-6, 0, 14), Vector3(6, 0, 14)]
    for k in hs.size():
        info.spawns.append({"kind": "brute" if k >= 5 else "thug", "pos": c + hs[k], "tag": "hideout"})

static func _arena(root: Node3D, c: Vector3, info: Dictionary) -> void:
    bmesh(Model.cyl(18.0, 18.0, 0.14, 20), Model.mat(Color(0.18, 0.1, 0.08)), c + Vector3(0, 0.09, 0))
    var wm := Model.mat(Color(0.2, 0.17, 0.16), 0.0, 0.8)
    var r := 18.5
    var seg := 2.0 * r * sin(PI / 10.0) * 1.08
    for k in 10:
        if k == 5:
            continue
        var a := float(k) * TAU / 10.0
        sbox(root, c + Vector3(cos(a) * r, 3.5, sin(a) * r), Vector3(seg, 7.0, 1.4), wm, true, -a - PI / 2.0)
    for k in [2, 4, 6, 8]:
        var a := float(k) * TAU / 10.0 + PI / 10.0
        var bp := c + Vector3(cos(a) * 15.0, 0, sin(a) * 15.0)
        sbox(root, bp + Vector3(0, 1.5, 0), Vector3(1.2, 3.0, 1.2), wm)
        bmesh(Model.cyl(0.0, 0.45, 1.0, 6), Model.mat(Color(1.0, 0.45, 0.1), 4.0), bp + Vector3(0, 3.5, 0))
    var l := OmniLight3D.new()
    l.position = c + Vector3(0, 6, 0)
    l.light_color = Color(1.0, 0.4, 0.15)
    l.light_energy = 2.2
    l.omni_range = 26.0
    root.add_child(l)
    var sign := Label3D.new()
    sign.text = "THE FOUNDRY"
    sign.position = c + Vector3(-r - 0.8, 8.0, 0)
    sign.rotation.y = -PI / 2
    sign.font_size = 96
    sign.pixel_size = 0.012
    sign.modulate = Color(1.0, 0.55, 0.2)
    sign.outline_size = 10
    root.add_child(sign)
    info["arena"] = c
    info["arena_r"] = 17.5

static func _package(root: Node3D, p: Vector3) -> Node3D:
    var n := Node3D.new()
    n.position = p
    root.add_child(n)
    Model.add_mesh(n, Model.box(Vector3(0.9, 0.7, 0.9)), Model.mat(Color(0.55, 0.4, 0.22)), Vector3(0, 0.35, 0))
    Model.add_mesh(n, Model.box(Vector3(0.95, 0.12, 0.95)), Model.mat(Color(0.2, 0.9, 1.0), 3.0), Vector3(0, 0.5, 0))
    n.visible = false
    return n

static func _beam(root: Node3D, c: Color) -> MeshInstance3D:
    var mi := Model.add_mesh(root, Model.cyl(0.5, 0.5, 70.0, 10), Model.glow_mat(c, 0.22), Vector3(0, 35, 0))
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mi.visible = false
    return mi

static func make_bag(root: Node3D, p: Vector3) -> Node3D:
    var n := Node3D.new()
    n.position = p
    root.add_child(n)
    Model.add_mesh(n, Model.sph(0.32), Model.mat(Color(0.3, 1.0, 0.5), 3.0), Vector3(0, 0.45, 0))
    var b := Model.add_mesh(n, Model.cyl(0.12, 0.12, 12.0, 6), Model.glow_mat(Color(0.3, 1.0, 0.5), 0.25), Vector3(0, 6, 0))
    b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var l := OmniLight3D.new()
    l.position = Vector3(0, 0.8, 0)
    l.light_color = Color(0.3, 1.0, 0.5)
    l.light_energy = 1.4
    l.omni_range = 5.0
    n.add_child(l)
    return n
