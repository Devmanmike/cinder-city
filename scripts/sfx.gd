extends Node
## Tiny procedural sound bank, synthesized at startup so the project needs no audio files.

const RATE := 22050
var bank := {}
var players: Array = []
var next := 0
var main

func setup(m) -> void:
    main = m
    for i in 14:
        var p := AudioStreamPlayer.new()
        add_child(p)
        players.append(p)
    bank["swing"] = _synth(0.22, 300.0, 120.0, 0.85, 0.15, 0.08, 0.35, 0.6)
    bank["swing_heavy"] = _synth(0.38, 180.0, 60.0, 0.85, 0.2, 0.18, 0.25, 0.75)
    bank["enemy_swing"] = _synth(0.25, 200.0, 90.0, 0.8, 0.2, 0.1, 0.3, 0.55)
    bank["hit"] = _synth(0.16, 140.0, 50.0, 0.6, 0.6, 0.005, 0.5, 0.9)
    bank["hit_heavy"] = _synth(0.3, 90.0, 35.0, 0.55, 0.8, 0.005, 0.4, 1.0)
    bank["block"] = _clang()
    bank["roll"] = _synth(0.28, 120.0, 80.0, 0.9, 0.1, 0.05, 0.15, 0.5)
    bank["hurt"] = _synth(0.25, 160.0, 70.0, 0.4, 0.7, 0.005, 0.4, 0.85)
    bank["death"] = _synth(1.8, 110.0, 38.0, 0.25, 0.9, 0.02, 0.2, 0.9)
    bank["kindle"] = _synth(1.1, 220.0, 660.0, 0.5, 0.5, 0.3, 0.3, 0.6)
    bank["coin"] = _blip([988.0, 1319.0], 0.09)
    bank["job"] = _blip([523.0, 659.0, 784.0, 1047.0], 0.11)
    bank["flask"] = _blip([392.0, 523.0, 659.0], 0.12)
    bank["roar"] = _synth(1.4, 85.0, 55.0, 0.55, 0.8, 0.15, 0.25, 1.0)
    bank["slam"] = _synth(0.7, 70.0, 30.0, 0.7, 0.8, 0.005, 0.3, 1.0)
    bank["crash"] = _synth(0.5, 90.0, 40.0, 0.9, 0.4, 0.005, 0.6, 0.9)
    bank["door"] = _synth(0.15, 260.0, 120.0, 0.4, 0.5, 0.005, 0.5, 0.5)

func play(name: String, pos: Vector3 = Vector3.INF, pitch_var: float = 0.08) -> void:
    if not bank.has(name):
        return
    var vol := 0.0
    if pos != Vector3.INF and main != null and main.camera != null:
        var d: float = main.camera.global_position.distance_to(pos)
        if d > 45.0:
            return
        vol = -d * 0.45
    var p: AudioStreamPlayer = players[next]
    next = (next + 1) % players.size()
    p.stream = bank[name]
    p.volume_db = vol - 4.0
    p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
    p.play()

func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
    var bytes := PackedByteArray()
    bytes.resize(samples.size() * 2)
    for i in samples.size():
        bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
    var w := AudioStreamWAV.new()
    w.format = AudioStreamWAV.FORMAT_16_BITS
    w.mix_rate = RATE
    w.stereo = false
    w.data = bytes
    return w

## Noise + sweeping tone through a one-pole low-pass, with attack/decay envelope.
func _synth(dur: float, f0: float, f1: float, noise: float, tone: float, attack: float, lp: float, gain: float) -> AudioStreamWAV:
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var ph := 0.0
    var y := 0.0
    for i in n:
        var t := float(i) / float(n)
        var f := lerpf(f0, f1, t)
        ph += f / RATE
        var tn := sin(ph * TAU) + 0.35 * sin(ph * TAU * 2.0)
        var s := tone * tn + noise * randf_range(-1.0, 1.0)
        y += lp * (s - y)
        var tt := t * dur
        var env := minf(tt / maxf(attack, 0.001), 1.0) * pow(1.0 - t, 2.0)
        out[i] = y * env * gain
    return _wav(out)

func _clang() -> AudioStreamWAV:
    var dur := 0.45
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in n:
        var t := float(i) / RATE
        var env := exp(-t * 9.0)
        var s := sin(t * TAU * 1240.0) * 0.5 + sin(t * TAU * 1873.0) * 0.3 + sin(t * TAU * 2650.0) * 0.2
        if t < 0.01:
            s += randf_range(-1.0, 1.0)
        out[i] = s * env * 0.6
    return _wav(out)

func _blip(notes: Array, step: float) -> AudioStreamWAV:
    var dur := step * notes.size() + 0.25
    var n := int(dur * RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    for i in n:
        var t := float(i) / RATE
        var k := mini(int(t / step), notes.size() - 1)
        var lt := t - float(k) * step
        var env := exp(-lt * 7.0) * minf(lt * 200.0, 1.0)
        var f: float = notes[k]
        out[i] = (sin(t * TAU * f) + 0.3 * sin(t * TAU * f * 2.0)) * env * 0.35
    return _wav(out)
