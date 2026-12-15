extends RefCounted
## Low-poly primitive models and code-driven poses, shared by the player, remote players and enemies.

static var _mats := {}
static var flash_mat: StandardMaterial3D
static var tele_mat: StandardMaterial3D

static func mat(c: Color, emit: float = 0.0, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
    var key := "%s|%s|%s|%s" % [c.to_html(), emit, rough, metal]
    if _mats.has(key):
        return _mats[key]
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = rough
    m.metallic = metal
    if emit > 0.0:
        m.emission_enabled = true
        m.emission = c
        m.emission_energy_multiplier = emit
    _mats[key] = m
    return m

static func glow_mat(c: Color, alpha: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(c.r, c.g, c.b, alpha)
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    m.no_depth_test = false
    return m

static func get_flash() -> StandardMaterial3D:
    if flash_mat == null:
        flash_mat = StandardMaterial3D.new()
        flash_mat.albedo_color = Color(1, 1, 1, 0.55)
        flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return flash_mat

static func get_tele() -> StandardMaterial3D:
    if tele_mat == null:
        tele_mat = mat(Color(1.0, 0.18, 0.05), 5.0, 0.4)
    return tele_mat

static func add_mesh(parent: Node3D, m: Mesh, material: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = m
    mi.material_override = material
    mi.position = pos
    mi.rotation = rot
    if nm != "":
        mi.name = nm
    parent.add_child(mi)
    return mi

static func box(s: Vector3) -> BoxMesh:
    var b := BoxMesh.new()
    b.size = s
    return b

static func caps(r: float, h: float) -> CapsuleMesh:
    var c := CapsuleMesh.new()
    c.radius = r
    c.height = h
    c.radial_segments = 8
    c.rings = 2
    return c

static func sph(r: float) -> SphereMesh:
    var s := SphereMesh.new()
    s.radius = r
    s.height = r * 2.0
    s.radial_segments = 8
    s.rings = 5
    return s

static func cyl(rt: float, rb: float, h: float, seg: int = 8) -> CylinderMesh:
    var c := CylinderMesh.new()
    c.top_radius = rt
    c.bottom_radius = rb
    c.height = h
    c.radial_segments = seg
    c.rings = 1
    return c

static func tf(pos: Vector3, rot: Vector3 = Vector3.ZERO) -> Transform3D:
    return Transform3D(Basis.from_euler(rot), pos)

## Merges [mesh, material, Transform3D] parts into one ArrayMesh with one surface per material.
## Fewer mesh instances matter a lot for WebGL and phones.
static func merged(parts: Array) -> ArrayMesh:
    var groups := {}
    var order: Array = []
    for p in parts:
        if not groups.has(p[1]):
            groups[p[1]] = []
            order.append(p[1])
        groups[p[1]].append(p)
    var am := ArrayMesh.new()
    for m in order:
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        for p in groups[m]:
            st.append_from(p[0], 0, p[2])
        st.commit(am)
        am.surface_set_material(am.get_surface_count() - 1, m)
    return am

static func add_merged(parent: Node3D, parts: Array, pos: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = merged(parts)
    mi.position = pos
    if nm != "":
        mi.name = nm
    parent.add_child(mi)
    return mi

## Builds a humanoid. Origin at the feet, facing -Z. weapon: sword, pipe, hammer, cleaver.
static func humanoid(body: Color, skin: Color, weapon: String, sc: float = 1.0, shield: bool = false, eye: Color = Color(1.0, 0.55, 0.15)) -> Node3D:
    var root := Node3D.new()
    var rig := Node3D.new()
    rig.name = "Rig"
    rig.position = Vector3(0, 0.95, 0)
    root.add_child(rig)
    var cloth := mat(body)
    var dark := mat(body.darkened(0.5))
    var tparts: Array = [[caps(0.3, 0.95), cloth, tf(Vector3(0, 0.15, 0))], [box(Vector3(0.66, 0.16, 0.34)), dark, tf(Vector3(0, 0.5, 0))]]
    if shield:
        tparts.append([box(Vector3(0.55, 0.95, 0.05)), mat(body.darkened(0.25)), tf(Vector3(0, 0.12, 0.3), Vector3(0.12, 0, 0))])
    add_merged(rig, tparts, Vector3.ZERO, "Torso")
    add_merged(rig, [[sph(0.21), mat(skin), tf(Vector3.ZERO)], [box(Vector3(0.2, 0.045, 0.06)), mat(eye, 4.0), tf(Vector3(0, 0.02, -0.18))], [cyl(0.17, 0.25, 0.16), dark, tf(Vector3(0, 0.14, 0.02))]], Vector3(0, 0.82, 0), "Head")
    var legm := box(Vector3(0.17, 0.75, 0.2))
    var armm := box(Vector3(0.14, 0.62, 0.14))
    for side in [-1, 1]:
        var leg := Node3D.new()
        leg.name = "LegL" if side < 0 else "LegR"
        leg.position = Vector3(0.14 * side, -0.2, 0)
        rig.add_child(leg)
        add_mesh(leg, legm, dark, Vector3(0, -0.37, 0))
        var arm := Node3D.new()
        arm.name = "ArmL" if side < 0 else "ArmR"
        arm.position = Vector3(0.4 * side, 0.5, 0)
        rig.add_child(arm)
        add_mesh(arm, armm, cloth, Vector3(0, -0.3, 0))
        var hand := Node3D.new()
        hand.name = "Hand"
        hand.position = Vector3(0, -0.6, 0)
        arm.add_child(hand)
    var hand_r: Node3D = rig.get_node("ArmR/Hand")
    var steel := mat(Color(0.72, 0.74, 0.8), 0.0, 0.3, 0.7)
    var wparts: Array = []
    match weapon:
        "sword":
            wparts = [[box(Vector3(0.05, 0.11, 1.05)), steel, tf(Vector3(0, 0, -0.62))], [box(Vector3(0.32, 0.05, 0.07)), mat(Color(0.55, 0.42, 0.2), 0.0, 0.4, 0.6), tf(Vector3(0, 0, -0.1))]]
        "pipe":
            wparts = [[cyl(0.04, 0.04, 0.95, 6), mat(Color(0.35, 0.3, 0.27), 0.0, 0.6, 0.5), tf(Vector3(0, 0, -0.42), Vector3(PI / 2, 0, 0))]]
        "hammer":
            wparts = [[cyl(0.05, 0.05, 1.3, 6), mat(Color(0.3, 0.22, 0.15)), tf(Vector3(0, 0, -0.55), Vector3(PI / 2, 0, 0))], [box(Vector3(0.55, 0.36, 0.36)), mat(Color(0.3, 0.3, 0.33), 0.0, 0.5, 0.7), tf(Vector3(0, 0, -1.2))]]
        "cleaver":
            wparts = [[cyl(0.06, 0.06, 0.6, 6), mat(Color(0.2, 0.15, 0.1)), tf(Vector3(0, 0, -0.2), Vector3(PI / 2, 0, 0))], [box(Vector3(0.1, 0.55, 1.7)), mat(Color(0.45, 0.42, 0.42), 0.0, 0.35, 0.8), tf(Vector3(0, -0.12, -1.3))], [box(Vector3(0.11, 0.08, 1.7)), mat(Color(1.0, 0.45, 0.1), 2.5), tf(Vector3(0, -0.4, -1.3))]]
    var wm: Array = []
    if not wparts.is_empty():
        wm.append(add_merged(hand_r, wparts, Vector3.ZERO, "Weapon"))
    if shield:
        var sh := Node3D.new()
        sh.name = "Shield"
        rig.add_child(sh)
        add_merged(sh, [[box(Vector3(0.07, 0.72, 0.56)), mat(Color(0.38, 0.28, 0.18), 0.0, 0.7, 0.3), tf(Vector3.ZERO)], [box(Vector3(0.09, 0.2, 0.2)), mat(Color(0.7, 0.6, 0.35), 0.0, 0.3, 0.8), tf(Vector3.ZERO)]])
    root.set_meta("wmeshes", wm)
    root.scale = Vector3.ONE * sc
    return root

## Poses a humanoid. t: time (seconds) used for cycles, frac: 0..1 progress of an action.
static func pose(root: Node3D, state: String, t: float, frac: float, spd: float, combo: int = 0) -> void:
    var rig: Node3D = root.get_node("Rig")
    var al: Node3D = rig.get_node("ArmL")
    var ar: Node3D = rig.get_node("ArmR")
    var ll: Node3D = rig.get_node("LegL")
    var lr: Node3D = rig.get_node("LegR")
    var hand: Node3D = ar.get_node("Hand")
    var sh: Node3D = rig.get_node_or_null("Shield")
    rig.position = Vector3(0, 0.95, 0)
    rig.rotation = Vector3.ZERO
    ar.rotation = Vector3(0.25, 0, 0.12)
    hand.rotation = Vector3(-0.6, 0, 0)
    al.rotation = Vector3(0.15, 0, -0.12)
    ll.rotation = Vector3.ZERO
    lr.rotation = Vector3.ZERO
    var shield_front := false
    match state:
        "idle", "block", "drive":
            rig.position.y += sin(t * 2.2) * 0.012
            if state == "block":
                shield_front = true
                al.rotation = Vector3(1.3, 0.3, 0)
                rig.position.y -= 0.05
                var sw := sin(t * 6.0) * 0.25 * clampf(spd / 2.0, 0.0, 1.0)
                ll.rotation.x = sw
                lr.rotation.x = -sw
        "run":
            var k := clampf(spd / 5.0, 0.0, 1.4)
            var sw := sin(t * (8.0 + spd)) * 0.75 * k
            ll.rotation.x = sw
            lr.rotation.x = -sw
            al.rotation.x = -sw * 0.6 + 0.15
            ar.rotation.x = sw * 0.5 + 0.3
            rig.position.y += absf(cos(t * (8.0 + spd))) * 0.06 * k
            rig.rotation.x = -0.1 * k
        "light":
            var p0 := -1.3
            var p1 := 1.1
            if combo == 1:
                p0 = 1.1
                p1 = -1.3
            var k := smoothstep(0.28, 0.55, frac)
            var raise := minf(frac / 0.22, 1.0) * (1.0 - smoothstep(0.75, 1.0, frac))
            var phi := lerpf(p0, p1, k)
            ar.rotation = Vector3(lerpf(0.25, 1.4, raise), phi * raise, 0)
            hand.rotation.x = lerpf(-0.6, -1.4, raise)
            rig.rotation.y = -phi * 0.3 * raise
            rig.rotation.x = -0.15 * raise
            ll.rotation.x = -0.4 * raise
            lr.rotation.x = 0.3 * raise
        "heavy":
            var k := smoothstep(0.45, 0.62, frac)
            var raise := minf(frac / 0.35, 1.0) * (1.0 - smoothstep(0.85, 1.0, frac))
            ar.rotation = Vector3(lerpf(0.25, lerpf(2.7, 0.8, k), raise), 0, 0)
            hand.rotation.x = lerpf(-0.6, lerpf(0.0, -1.4, k), raise)
            al.rotation.x = ar.rotation.x * 0.8
            rig.rotation.x = lerpf(0.18, -0.4, k) * raise
            ll.rotation.x = -0.5 * raise
            lr.rotation.x = 0.4 * raise
        "roll":
            rig.rotation.x = -TAU * smoothstep(0.0, 0.85, frac)
            rig.position.y = 0.95 - 0.45 * sin(frac * PI)
            ll.rotation.x = 1.3 * sin(frac * PI)
            lr.rotation.x = 1.3 * sin(frac * PI)
            al.rotation.x = 1.0 * sin(frac * PI)
            ar.rotation.x = 1.0 * sin(frac * PI)
        "flask":
            var k := sin(frac * PI)
            al.rotation = Vector3(lerpf(0.15, 2.5, k), 0, 0.3 * k)
            rig.get_node("Head").rotation.x = 0.35 * k
        "hurt":
            var k := sin(frac * PI)
            rig.rotation.x = 0.4 * k
            ar.rotation.x = -0.3 * k
            al.rotation.x = -0.3 * k
        "dead":
            var k := minf(t * 1.8, 1.0)
            rig.rotation.x = lerpf(0.0, PI / 2.0, k)
            rig.position.y = lerpf(0.95, 0.25, k)
        "rest":
            rig.position.y = 0.55
            ll.rotation.x = 1.4
            lr.rotation.x = 1.4
            ar.rotation.x = 0.6
    if state != "rest" and state != "dead":
        rig.get_node("Head").rotation.x = 0.35 * sin(frac * PI) if state == "flask" else 0.0
    if sh != null:
        if shield_front:
            sh.position = Vector3(-0.12, 0.32, -0.48)
            sh.rotation = Vector3(0, -PI / 2, 0)
        else:
            sh.position = Vector3(-0.46, 0.12, 0.0)
            sh.rotation = Vector3(0, 0, -0.1)
