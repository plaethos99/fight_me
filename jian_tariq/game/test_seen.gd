extends SceneTree
# Which of the fighters' own pictures can ever be seen: every fighter, plain, in mirror colours and as a ghost.
# Prints SEEN <picture> <where>. Everything else in models/ is only still named by materials that the new look replaces,
# so prepare.py makes those tiny for the phone. This fails if a picture that shows has been made tiny.
# To renew seen_pictures.txt after changing a fighter's look, run this in the PC game and keep the SEEN lines.
var seen := {}
func _initialize(): call_deferred("go")
func note(t, why: String) -> void:
	if t is Texture2D and t.resource_path.begins_with("res://models/"):
		if not seen.has(t.resource_path): seen[t.resource_path] = {}
		seen[t.resource_path][why] = true
func look(m: Material, who: String) -> void:
	while m != null:
		if m is ShaderMaterial:
			for u in m.shader.get_shader_uniform_list():
				var v = m.get_shader_parameter(u["name"])
				if v is Array:
					for x in v: note(x, "%s:%s" % [who, u["name"]])
				else: note(v, "%s:%s" % [who, u["name"]])
		else:
			for p in m.get_property_list():
				if p["type"] == TYPE_OBJECT: note(m.get(p["name"]), "%s:%s" % [who, p["name"]])
		m = m.next_pass
func body(id: String, mirror: bool) -> Fighter:
	var f := Fighter.new()
	f.roster_id = id
	f.model_path = StanceData.ROSTER[id]["model"]
	f.mirror_tint = mirror
	root.add_child(f)
	return f
func scan(f: Fighter, who: String) -> void:
	for n in f._find_all(f._model_root):
		if n is GeometryInstance3D:
			look(n.material_override, who); look(n.material_overlay, who)
		if n is MeshInstance3D and n.mesh != null and n.material_override == null:
			for s in n.mesh.get_surface_count(): look(n.get_active_material(s), who)
func go() -> void:
	for id in StanceData.ROSTER:
		scan(body(id, false), id)
		scan(body(id, true), id)
		var g := body(id, false)
		MasterGhost.paint(g, Color.WHITE)
		scan(g, id + "-ghost")
	var bad := 0
	for p in seen:
		var where := " ".join(seen[p].keys())
		print("SEEN ", p.get_file(), " ", where)
		# only these two are ghosts in chapter 1
		var shows := Array(where.split(" ")).any(func(w): return not "-ghost" in w or w.begins_with("nadia") or w.begins_with("bintang"))
		if shows and (load(p) as Texture2D).get_width() <= 16:
			print("FAIL this one shows, but is tiny: ", p)
			bad += 1
	print("SEEN %s, %d pictures" % ["PASS" if bad == 0 and seen.size() > 50 else "FAIL", seen.size()])
	quit(bad)
