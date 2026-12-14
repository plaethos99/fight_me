extends Node3D
## Hit effects: sparks, rings, flashes and damage pop-ups. Port of the web game's FX section.

const N := 700
var mm: MultiMesh
var sp_pos := PackedVector3Array()
var sp_vel := PackedVector3Array()
var sp_col := PackedColorArray()
var sp_life := PackedFloat32Array()
var sp_max := PackedFloat32Array()
var sp_grav := PackedFloat32Array()
var sp_i := 0
var rings := []
var flashes := []
var pops := []
var camera: Camera3D

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float kind = 0.0; // 0 dot, 1 ring
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = kind < 0.5 ? pow(clamp(1.0 - r, 0.0, 1.0), 2.0) : smoothstep(0.78, 0.86, r) * (1.0 - smoothstep(0.94, 1.0, r));
	ALBEDO = color.rgb * a * color.a * 2.0;
}
"""
const SPARK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = pow(clamp(1.0 - r, 0.0, 1.0), 1.6);
	ALBEDO = COLOR.rgb * a * 1.8;
}
"""

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(.09, .09)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SPARK_SHADER
	sm.shader = sh
	quad.material = sm
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = N
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 30, 100))
	add_child(mi)
	sp_pos.resize(N); sp_vel.resize(N); sp_col.resize(N); sp_life.resize(N); sp_max.resize(N); sp_grav.resize(N)
	for i in N:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -99, 0)))
	var gsh := Shader.new()
	gsh.code = GLOW_SHADER
	for i in 14:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		m.mesh = q
		var mat := ShaderMaterial.new()
		mat.shader = gsh
		mat.set_shader_parameter("kind", 1.0)
		m.material_override = mat
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		rings.append({"m": m, "t": 0.0, "dur": 1.0, "s0": 0.0, "s1": 1.0, "flat": false, "o": 1.0, "c": Color.WHITE})
	for i in 8:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		m.mesh = q
		var mat := ShaderMaterial.new()
		mat.shader = gsh
		mat.set_shader_parameter("kind", 0.0)
		m.material_override = mat
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		flashes.append({"m": m, "t": 0.0, "dur": .15, "size": 1.0, "c": Color.WHITE})

func sparks(p: Vector3, dir: Vector3, n: int, color: Color, spd := 5.0, grav := 9.0, life := .45, spread := 1.0) -> void:
	for k in n:
		var i := sp_i
		sp_i = (sp_i + 1) % N
		sp_pos[i] = p
		var v := (Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * spread + dir).normalized() * spd * randf_range(.3, 1.2)
		v.y += randf_range(0, 1.5)
		sp_vel[i] = v
		sp_life[i] = life * randf_range(.5, 1.2)
		sp_max[i] = sp_life[i]
		sp_grav[i] = grav
		sp_col[i] = Color.WHITE if randf() < .35 else color

func ring(p: Vector3, color: Color, s0: float, s1: float, dur: float, flat := false, o := 1.0) -> void:
	var r = null
	for x in rings:
		if not x.m.visible:
			r = x
			break
	if r == null:
		r = rings[0]
	r.m.visible = true
	r.m.position = p
	r.c = color
	r.t = 0.0
	r.dur = dur
	r.s0 = s0
	r.s1 = s1
	r.flat = flat
	r.o = o
	if flat:
		r.m.rotation = Vector3(-PI / 2, 0, 0)

func flash(p: Vector3, color: Color, size: float, dur := .14) -> void:
	var f = null
	for x in flashes:
		if not x.m.visible:
			f = x
			break
	if f == null:
		f = flashes[0]
	f.m.visible = true
	f.m.position = p
	f.c = color
	f.t = 0.0
	f.dur = dur
	f.size = size

func popup(p: Vector3, txt: String, cls := "") -> void:
	var l := Label3D.new()
	l.text = txt
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = .0011
	l.font_size = 64 if cls == "big" else (34 if cls == "blk" else 46)
	l.outline_size = 14
	l.modulate = Color(1, .82, .25) if cls == "big" else (Color(.5, .83, 1) if cls == "blk" else Color.WHITE)
	l.outline_modulate = Color(0, 0, 0, .9)
	l.position = p
	add_child(l)
	pops.append({"l": l, "t": 0.0, "vx": randf_range(-.4, .4)})

func update(dt: float) -> void:
	for i in N:
		if sp_life[i] <= 0:
			continue
		sp_life[i] -= dt
		if sp_life[i] <= 0:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -99, 0)))
			continue
		var v := sp_vel[i]
		v.y -= sp_grav[i] * dt
		var dr := exp(-2.5 * dt)
		v.x *= dr
		v.z *= dr
		var p := sp_pos[i] + v * dt
		if p.y < .02:
			p.y = .02
			v.y *= -.3
		sp_vel[i] = v
		sp_pos[i] = p
		var a := sp_life[i] / sp_max[i]
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * (.6 + a * .6)), p))
		mm.set_instance_color(i, sp_col[i] * a * 1.6)
	for r in rings:
		if not r.m.visible:
			continue
		r.t += dt
		var u: float = r.t / r.dur
		if u >= 1:
			r.m.visible = false
			continue
		var s := lerpf(r.s0, r.s1, PL.ease_fn("out", u))
		r.m.scale = Vector3.ONE * s
		var c: Color = r.c
		c.a = (1 - u) * r.o
		r.m.material_override.set_shader_parameter("color", c)
		if not r.flat and camera:
			r.m.global_basis = camera.global_basis.scaled(Vector3.ONE * s)
	for f in flashes:
		if not f.m.visible:
			continue
		f.t += dt
		var u: float = f.t / f.dur
		if u >= 1:
			f.m.visible = false
			continue
		var c: Color = f.c
		c.a = 1 - u
		f.m.material_override.set_shader_parameter("color", c)
		if camera:
			f.m.global_basis = camera.global_basis.scaled(Vector3.ONE * f.size * (.6 + u * .8))
	for i in range(pops.size() - 1, -1, -1):
		var q = pops[i]
		q.t += dt
		q.l.position.y += dt * .9
		q.l.position.x += q.vx * dt
		if q.t > .9:
			q.l.queue_free()
			pops.remove_at(i)
			continue
		q.l.modulate.a = 1.0 if q.t < .6 else 1.0 - (q.t - .6) / .3
		q.l.scale = Vector3.ONE * (1.8 - q.t * 10 if q.t < .08 else 1.0)
